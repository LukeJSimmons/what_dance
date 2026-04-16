class AiRateLimitError < StandardError
  attr_reader :retry_after

  def initialize(retry_after: nil)
    @retry_after = retry_after
    msg = retry_after ? "AI rate limited — retry in #{retry_after}" : "AI rate limited"
    super(msg)
  end
end

# Thin composer + HTTP client over the Groq API.
#
# The prompt content for the two concerns — "what are this song's details?"
# and "which dances suit it?" — lives in `Ai::SongDetailsPrompt` and
# `Ai::DanceRecommendationsPrompt` respectively. This class stitches their
# contributions into a single combined prompt (so one song analysis still
# costs one primary API call) and dispatches parsing back to each.
#
# Public API:
#   - #estimate_and_recommend → single call that returns { audio_features:, recommendations:, gate_corrected: }
#   - #refine_recommendations → single call that returns { genre:, recommendations: } (used for user-correction rematching)
class AiAnalysisService
  MODEL = "llama-3.3-70b-versatile"
  GROQ_API_URL = "https://api.groq.com/openai/v1/chat/completions"

  def initialize(song:, rule_matches: [], double_time_matches: [], research_snippets: [])
    @song = song
    @rule_matches = rule_matches
    @double_time_rule_matches = double_time_matches
    @research_snippets = research_snippets
    @conn = Faraday.new do |f|
      f.response :raise_error
    end
  end

  # Estimate audio features AND recommend dances in a single combined call.
  # Keeps the budget at 1 primary API call (the 3/4 gate may add follow-ups).
  # Returns { audio_features:, recommendations:, gate_corrected: } or nil on failure.
  def estimate_and_recommend
    response = call_groq(combined_user_prompt, system: combined_system_prompt)
    json = parse_json(response)
    return nil unless json

    audio_features = Ai::SongDetailsPrompt.parse(json)
    return nil unless audio_features

    recommendations = Ai::DanceRecommendationsPrompt.parse(
      json, rule_matches: @rule_matches, double_time_matches: @double_time_rule_matches
    )

    gate_corrected = false

    if audio_features[:time_signature] == 4
      if Ai::SongDetailsPrompt.never_three_four_genre?(audio_features[:genre])
        Rails.logger.info "Skipping 3/4 gate for \"#{@song.title}\" — non-3/4 genre (#{audio_features[:genre]})"
      else
        audio_features, recommendations, gate_corrected = run_time_signature_gate(audio_features, recommendations)
      end
    end

    { audio_features: audio_features, recommendations: recommendations, gate_corrected: gate_corrected }
  rescue AiRateLimitError
    raise
  rescue StandardError => e
    Rails.logger.error "AI combined analysis failed: #{e.message}"
    nil
  end

  # Recommend dances when audio features are already known (e.g., from Spotify).
  # Returns { genre:, recommendations: } — falls back to rule-match defaults
  # on any AI failure.
  def refine_recommendations
    response = call_groq(
      Ai::DanceRecommendationsPrompt.refinement_user_prompt(
        song: @song,
        rule_matches: @rule_matches,
        double_time_matches: @double_time_rule_matches
      ),
      system: Ai::DanceRecommendationsPrompt.refinement_system_prompt
    )
    json = parse_json(response)
    return default_recommendation_result unless json

    {
      genre: json["genre"].presence,
      recommendations: Ai::DanceRecommendationsPrompt.parse(
        json, rule_matches: @rule_matches, double_time_matches: @double_time_rule_matches
      )
    }
  rescue AiRateLimitError
    raise
  rescue StandardError => e
    Rails.logger.error "AI refinement failed: #{e.message}"
    default_recommendation_result
  end

  private

  # --- Prompt composition (combined mode) ---

  def combined_system_prompt
    <<~PROMPT
      You are a music expert and dance instructor. Given a song's metadata and a dance catalog:
      1. Estimate the song's tempo (BPM), time signature, and energy level
      2. Recommend appropriate partner dances, considering tempo, genre, energy, and cultural context

      Respond ONLY with valid JSON in this exact format:
      {
        #{indent(Ai::SongDetailsPrompt.combined_schema_fragment, 2)},
        #{indent(Ai::DanceRecommendationsPrompt.combined_schema_fragment, 2)}
      }

      #{Ai::SongDetailsPrompt.combined_system_rules}
      #{Ai::DanceRecommendationsPrompt.combined_system_rules}
    PROMPT
  end

  def combined_user_prompt
    <<~PROMPT
      #{Ai::SongDetailsPrompt.combined_user_fragment(@song, research_snippets: @research_snippets)}

      #{Ai::DanceRecommendationsPrompt.combined_user_fragment}
    PROMPT
  end

  # Indent every line except the first by `spaces`, so an already-indented
  # heredoc fragment slots neatly inside a surrounding JSON block.
  def indent(text, spaces)
    pad = " " * spaces
    text.each_line.with_index.map { |line, i| i.zero? ? line : "#{pad}#{line}" }.join
  end

  # --- 3/4 time-signature gate ---

  # Returns [audio_features, recommendations, gate_corrected]
  def run_time_signature_gate(audio_features, recommendations)
    gate_response = call_groq(
      Ai::SongDetailsPrompt.gate_user_prompt(@song),
      system: Ai::SongDetailsPrompt.gate_system_prompt
    )
    corrected = JSON.parse(gate_response)["time_signature"].to_i
    return [audio_features, recommendations, false] unless corrected == 3

    Rails.logger.info "Time signature gate corrected \"#{@song.title}\" from 4/4 to 3/4"
    new_features = audio_features.merge(time_signature: 3)

    recs_response = call_groq(
      Ai::DanceRecommendationsPrompt.three_four_user_prompt(song: @song, audio_features: new_features),
      system: Ai::DanceRecommendationsPrompt.three_four_system_prompt
    )
    recs_json = JSON.parse(recs_response)
    new_recommendations = Ai::DanceRecommendationsPrompt.parse(
      recs_json, rule_matches: @rule_matches, double_time_matches: @double_time_rule_matches
    )

    [new_features, new_recommendations, true]
  rescue AiRateLimitError
    raise
  rescue StandardError => e
    Rails.logger.warn "Time signature gate failed, keeping 4/4 result: #{e.message}"
    [audio_features, recommendations, false]
  end

  # --- HTTP + parsing helpers ---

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

  def parse_json(response)
    return nil if response.blank?
    JSON.parse(response)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse AI response: #{e.message}"
    nil
  end

  def default_recommendation_result
    {
      genre: nil,
      recommendations: Ai::DanceRecommendationsPrompt.default_recommendations(rule_matches: @rule_matches)
    }
  end
end
