class AiRateLimitError < StandardError
  attr_reader :retry_after

  def initialize(retry_after: nil)
    @retry_after = retry_after
    msg = retry_after ? "AI rate limited — retry in #{retry_after}" : "AI rate limited"
    super(msg)
  end
end

class AiAnalysisService
  MODEL = "llama-3.3-70b-versatile"
  GROQ_API_URL = "https://api.groq.com/openai/v1/chat/completions"

  def initialize(song:, rule_matches: [])
    @song = song
    @rule_matches = rule_matches
    @conn = Faraday.new do |f|
      f.response :raise_error
    end
  end

  # Single call that estimates audio features AND recommends dances.
  # Used when Spotify audio features are unavailable — cuts API calls from 2 to 1.
  # Returns { audio_features: {...}, recommendations: [...] } or nil on failure.
  def estimate_and_recommend
    prompt = build_combined_prompt
    response = call_groq(prompt, system: combined_system_prompt)
    parse_combined_response(response)
  rescue AiRateLimitError
    raise
  rescue StandardError => e
    Rails.logger.error "AI combined analysis failed: #{e.message}"
    nil
  end

  # Used when Spotify audio features succeeded and we only need dance recommendations.
  def refine_recommendations
    prompt = build_refinement_prompt
    response = call_groq(prompt, system: refinement_system_prompt)
    parse_refinement_response(response)
  rescue AiRateLimitError
    raise
  rescue StandardError => e
    Rails.logger.error "AI refinement failed: #{e.message}"
    default_recommendations
  end

  private

  def call_groq(prompt, system:)
    response = @conn.post(GROQ_API_URL) do |req|
      req.headers["Authorization"] = "Bearer #{ENV.fetch("GROQ_API_KEY")}"
      req.headers["Content-Type"] = "application/json"
      req.body = {
        model: MODEL,
        messages: [
          { role: "system", content: system },
          { role: "user", content: prompt }
        ],
        response_format: { type: "json_object" }
      }.to_json
    end
    JSON.parse(response.body).dig("choices", 0, "message", "content")
  rescue Faraday::TooManyRequestsError => e
    parsed = parse_rate_limit_error(e)
    Rails.logger.warn "Groq rate limit hit — #{parsed[:quota_message]}, retry_after: #{parsed[:retry_after]}"
    raise AiRateLimitError.new(retry_after: parsed[:retry_after])
  end

  def parse_rate_limit_error(error)
    body = JSON.parse(error.response[:body]) rescue {}
    retry_after = error.response[:headers]&.dig("retry-after")
    {
      retry_after: retry_after ? "#{retry_after}s" : nil,
      quota_message: body.dig("error", "message")
    }
  rescue StandardError
    { retry_after: nil, quota_message: nil }
  end

  # --- Combined estimation + recommendation ---

  def combined_system_prompt
    <<~PROMPT
      You are a music expert and dance instructor. Given a song's metadata and a dance catalog:
      1. Estimate the song's tempo (BPM), time signature, and energy level
      2. Recommend appropriate partner dances, considering tempo, genre, energy, and cultural context

      Respond ONLY with valid JSON in this exact format:
      {
        "audio_features": {
          "tempo_reasoning": "<State whether you know this specific song's BPM from training data. If yes, give the known value. If not, explain what genre/energy cues you are using to estimate.>",
          "time_signature_reasoning": "<one sentence explaining why this song is 3/4 or 4/4>",
          "tempo": <number>,
          "time_signature": <integer>,
          "energy": <float 0.0-1.0>
        },
        "recommendations": [
          {"dance_name": "<name>", "confidence": <0.0-1.0>, "reasoning": "<brief explanation>", "double_time": <boolean>}
        ]
      }

      TIME SIGNATURE — determine this first, everything else follows from it:
      - Write time_signature_reasoning, then set the integer.
      - 4/4 is the overwhelming default. Pop, rock, R&B, hip-hop, Latin, flamenco, jazz, soul, film scores — nearly all are 4/4. When in doubt: 4.
      - 3/4 requires an unmistakable "ONE-two-three" waltz lilt felt on every measure. It is rare outside classical and folk. Certain examples: "My Favorite Things", "Moon River", "What a Wonderful World", Ed Sheeran's "Dive", "Manic Street Preachers - If You Tolerate This".
      - Spanish and Latin songs (flamenco, copla, bolero, salsa, bachata, cumbia) are almost always 4/4 or 2/4 — not 3/4. A dramatic or slow Spanish song is still 4/4.
      - If you feel any uncertainty, output 4.
      - CRITICAL: only recommend dances whose time signature matches the song's. 3/4 songs → 3/4 dances only. 4/4 songs → 4/4 dances only. Never mix.

      DOUBLE TIMING (only consider after time signature is settled):
      - If a song's tempo is roughly half a dance's BPM range, dancers can step at double time.
      - Set "double_time": true when a dance only works via double timing. Example: 90 BPM song → salsa at double time = ~180 BPM effective feel.

      TEMPO — write tempo_reasoning first:
      - If you have specific knowledge of this song's actual BPM from training data, use it exactly.
      - If you are estimating, anchor to genre: slow ballad 60-80, mid-tempo pop/R&B 90-110, uptempo pop 115-130, fast dance/Latin 130-160, very fast 160+.
      - Do not round to a suspiciously "clean" number (120, 100, 80) unless that is genuinely the tempo — most songs land on irregular values like 94.5 or 118.2.

      Other rules:
      - tempo: beats per minute (e.g., 120.0)
      - energy: 0.0 (very calm) to 1.0 (very energetic)
      - Include 1-8 dance recommendations ordered by confidence descending
      - A Latin pop song might suit salsa or bachata even at borderline tempo
      - A song's energy matters — low energy at cha cha tempo might better suit rumba
    PROMPT
  end

  def build_combined_prompt
    dance_catalog = Dance.all.map { |d|
      "#{d.name} (#{d.categories.join(', ')}): #{d.time_signature} time, #{d.min_tempo}-#{d.max_tempo} BPM"
    }.join("\n")

    <<~PROMPT
      Song: "#{@song.title}" by #{@song.artist}
      Album: #{@song.album || 'Unknown'}
      Genre: #{@song.genre || 'Unknown'}

      Available dances:
      #{dance_catalog}
    PROMPT
  end

  def parse_combined_response(response)
    return nil if response.blank?

    json = JSON.parse(response)
    features = json["audio_features"]
    return nil unless features

    {
      audio_features: {
        tempo: features["tempo"].to_f,
        time_signature: features["time_signature"].to_i,
        energy: features["energy"].to_f
      },
      recommendations: parse_recommendations_array(json["recommendations"] || [])
    }
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse AI combined response: #{e.message}"
    nil
  end

  # --- Refinement only (used when Spotify audio features succeeded) ---

  def refinement_system_prompt
    <<~PROMPT
      You are an expert dance instructor and DJ who knows which partner dances suit which songs.

      Given a song's details and a list of dances with their tempo ranges, determine which dances
      are the best fit. Consider not just tempo, but also the song's genre, energy, musical style,
      and cultural context.

      TIME SIGNATURE RULE (hard constraint): Only recommend dances whose time signature matches
      the song's. 3/4 songs → 3/4 dances only. 4/4 songs → 4/4 dances only. Never mix.

      DOUBLE TIMING (only consider after time signature is confirmed):
      If a song's tempo is roughly half a dance's BPM range, dancers can step at double time.
      Set "double_time": true when a dance only works via double timing.

      For example:
      - A Latin pop song might suit salsa or bachata even if the tempo is borderline
      - A jazz standard might suit foxtrot even at a slightly fast tempo
      - A song's energy level matters — a low-energy song at cha cha tempo might be better for rumba

      Respond ONLY with valid JSON array in this format, no other text:
      [{"dance_name": "<name>", "confidence": <0.0-1.0>, "reasoning": "<brief explanation>", "double_time": <boolean>}]

      Include:
      1. All dances from the rule matches that are genuinely good fits (confidence 0.6+)
      2. Any additional dances not in the rule matches that would work well, including double-time options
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
    parse_recommendations_array(dances_data)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse AI refinement response: #{e.message}"
    default_recommendations
  end

  def parse_recommendations_array(dances_data)
    rule_match_names = @rule_matches.map(&:name)

    dances_data.map do |d|
      match_type = if d["double_time"]
        "double_time"
      elsif rule_match_names.include?(d["dance_name"])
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
