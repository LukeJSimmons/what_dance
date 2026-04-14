class AiAnalysisService
  MODEL = "gemini-2.0-flash"

  def initialize(song:, rule_matches: [])
    @song = song
    @rule_matches = rule_matches
    @client = Gemini.new(
      credentials: { service: "generative-language-api", api_key: ENV.fetch("GEMINI_API_KEY") },
      options: { model: MODEL, server_sent_events: false }
    )
  end

  def estimate_audio_features
    prompt = build_estimation_prompt
    response = call_gemini(prompt, system: estimation_system_prompt)
    parse_estimation_response(response)
  rescue StandardError => e
    Rails.logger.error "AI estimation failed: #{e.message}"
    nil
  end

  def refine_recommendations
    prompt = build_refinement_prompt
    response = call_gemini(prompt, system: refinement_system_prompt)
    parse_refinement_response(response)
  rescue StandardError => e
    Rails.logger.error "AI refinement failed: #{e.message}"
    default_recommendations
  end

  private

  def call_gemini(prompt, system:)
    response = @client.generate_content({
      contents: { role: "user", parts: { text: prompt } },
      systemInstruction: { parts: { text: system } }
    })
    response.dig("candidates", 0, "content", "parts", 0, "text")
  end

  def estimation_system_prompt
    <<~PROMPT
      You are a music analysis expert. Given a song's metadata, estimate its tempo (BPM), time signature, and energy level.

      Respond ONLY with valid JSON in this exact format, no other text:
      {"tempo": <number>, "time_signature": <integer>, "energy": <float 0.0-1.0>}

      Rules:
      - tempo: beats per minute as a number (e.g., 120.0)
      - time_signature: beats per measure as integer (commonly 3 or 4)
      - energy: 0.0 (very calm) to 1.0 (very energetic)
    PROMPT
  end

  def build_estimation_prompt
    parts = ["Estimate the tempo, time signature, and energy for this song:"]
    parts << "Title: #{@song.title}"
    parts << "Artist: #{@song.artist}"
    parts << "Album: #{@song.album}" if @song.album.present?
    parts << "Genre: #{@song.genre}" if @song.genre.present?
    parts.join("\n")
  end

  def parse_estimation_response(response)
    return nil if response.blank?

    json = JSON.parse(response)
    {
      tempo: json["tempo"].to_f,
      time_signature: json["time_signature"].to_i,
      energy: json["energy"].to_f
    }
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse AI estimation response: #{e.message}"
    nil
  end

  def refinement_system_prompt
    <<~PROMPT
      You are an expert dance instructor and DJ who knows which partner dances suit which songs.

      Given a song's details and a list of dances with their tempo ranges, determine which dances
      are the best fit. Consider not just tempo, but also the song's genre, energy, musical style,
      and cultural context.

      For example:
      - A Latin pop song might suit salsa or bachata even if the tempo is borderline
      - A jazz standard might suit foxtrot even at a slightly fast tempo
      - A song's energy level matters — a low-energy song at cha cha tempo might be better for rumba

      Respond ONLY with valid JSON array in this format, no other text:
      [{"dance_name": "<name>", "confidence": <0.0-1.0>, "reasoning": "<brief explanation>"}]

      Include:
      1. All dances from the rule matches that are genuinely good fits (confidence 0.6+)
      2. Any additional dances not in the rule matches that would work well
      3. Do NOT include dances that are poor fits just because they matched tempo rules

      Order by confidence descending. Limit to 8 dances maximum.
    PROMPT
  end

  def build_refinement_prompt
    dance_catalog = Dance.all.map { |d|
      "#{d.name} (#{d.categories.join(', ')}): #{d.time_signature} time, #{d.min_tempo}-#{d.max_tempo} BPM"
    }.join("\n")

    rule_match_names = @rule_matches.map(&:name).join(", ")

    <<~PROMPT
      Song: "#{@song.title}" by #{@song.artist}
      Album: #{@song.album || 'Unknown'}
      Tempo: #{@song.tempo} BPM
      Time Signature: #{@song.time_signature}/4
      Energy: #{@song.energy || 'Unknown'}
      Genre: #{@song.genre || 'Unknown'}

      Rule-based tempo matches: #{rule_match_names.presence || 'None'}

      Available dances:
      #{dance_catalog}

      Which dances are the best fit for this song? Consider genre, style, and energy beyond just tempo.
    PROMPT
  end

  def parse_refinement_response(response)
    return default_recommendations if response.blank?

    dances_data = JSON.parse(response)
    rule_match_names = @rule_matches.map(&:name)

    dances_data.map do |d|
      match_type = if rule_match_names.include?(d["dance_name"])
        "both"
      else
        "ai_recommended"
      end

      {
        dance_name: d["dance_name"],
        confidence: d["confidence"].to_f.clamp(0.0, 1.0),
        reasoning: d["reasoning"],
        match_type: match_type
      }
    end
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse AI refinement response: #{e.message}"
    default_recommendations
  end

  def default_recommendations
    @rule_matches.map do |dance|
      {
        dance_name: dance.name,
        confidence: 0.5,
        reasoning: "Matched by tempo and time signature rules",
        match_type: "tempo_match"
      }
    end
  end
end
