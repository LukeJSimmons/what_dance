module Ai
  # Owns the "dance recommendations" side of the AI prompt: matching a
  # song to appropriate partner dances given its audio features.
  #
  # Used in three places:
  #   1. Combined mode — contributes its schema/rules/user fragment to the
  #      single combined call alongside SongDetailsPrompt.
  #   2. Refinement mode — provides the full standalone prompt used when
  #      Spotify already supplied audio features.
  #   3. 3/4 gate correction — provides the 3/4-only re-recommendation
  #      prompt triggered when the time-signature gate flips a verdict.
  #
  # Edit this file to change anything about HOW dances are recommended,
  # without affecting song-details estimation.
  module DanceRecommendationsPrompt
    module_function

    # --- Combined prompt contributions ---

    def combined_schema_fragment
      <<~JSON.chomp
        "recommendations": [
          {"dance_name": "<name>", "confidence": <0.0-1.0>, "reasoning": "<brief explanation>", "double_time": <boolean>}
        ]
      JSON
    end

    def combined_system_rules
      <<~TEXT
        DANCE RECOMMENDATIONS:
        - CRITICAL time-signature rule: only recommend dances whose time signature matches the song's. 3/4 songs → 3/4 dances only. 4/4 songs → 4/4 dances only. Never mix.
        - DOUBLE TIMING (only consider after time signature is settled): if a song's tempo is roughly half a dance's BPM range, dancers can step at double time. Set "double_time": true when a dance only works via double timing. Example: 90 BPM song → salsa at double time = ~180 BPM effective feel.
        - Include 1-8 dance recommendations ordered by confidence descending.
        - A Latin pop song might suit salsa or bachata even at borderline tempo.
        - A song's energy matters — low energy at cha cha tempo might better suit rumba.
      TEXT
    end

    def combined_user_fragment
      <<~TEXT.chomp
        Available dances:
        #{dance_catalog}
      TEXT
    end

    # --- Refinement prompt (standalone — used when Spotify supplied features) ---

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

        Respond ONLY with valid JSON object in this format, no other text:
        {
          "genre": "<primary music genre as a short lowercase string, e.g. 'latin pop', 'jazz', 'rock', 'r&b', 'country'>",
          "recommendations": [{"dance_name": "<name>", "confidence": <0.0-1.0>, "reasoning": "<brief explanation>", "double_time": <boolean>}]
        }

        Include:
        1. All dances from the rule matches that are genuinely good fits (confidence 0.6+)
        2. Any additional dances not in the rule matches that would work well, including double-time options
        3. Do NOT include dances that are poor fits just because they matched tempo rules

        Order by confidence descending. Limit to 8 dances maximum.
      PROMPT
    end

    def refinement_user_prompt(song:, rule_matches:, double_time_matches:)
      rule_match_names = rule_matches.map(&:name).join(", ")
      double_time_names = double_time_matches.map(&:name).join(", ")

      <<~PROMPT
        Song: "#{song.title}" by #{song.artist}
        Album: #{song.album || 'Unknown'}
        Tempo: #{song.tempo} BPM
        Time Signature: #{song.time_signature}/4
        Energy: #{song.energy || 'Unknown'}
        Genre: #{song.genre || 'Unknown'}

        Rule-based tempo matches: #{rule_match_names.presence || 'None'}
        Rule-based double-time candidates: #{double_time_names.presence || 'None'}

        Available dances:
        #{dance_catalog}

        Which dances are the best fit for this song? Consider genre, style, and energy beyond just tempo.
      PROMPT
    end

    # --- 3/4 gate re-recommendation (standalone — triggered after gate correction) ---

    def three_four_system_prompt
      <<~PROMPT
        You are an expert dance instructor. A song has been confirmed as 3/4 waltz time.
        Recommend partner dances from the provided 3/4 dance list that best suit this song.
        Consider tempo, energy, genre, and style.

        Respond ONLY with valid JSON: {"recommendations": [{"dance_name": "<name>", "confidence": <0.0-1.0>, "reasoning": "<brief explanation>", "double_time": false}]}

        Order by confidence descending. Maximum 8 dances.
      PROMPT
    end

    def three_four_user_prompt(song:, audio_features:)
      three_four_dances = Dance.where(time_signature: 3).map { |d|
        "#{d.name} (#{d.categories.join(', ')}): #{d.min_tempo}-#{d.max_tempo} BPM"
      }.join("\n")

      <<~PROMPT
        Song: "#{song.title}" by #{song.artist}
        Album: #{song.album || 'Unknown'}
        Tempo: #{audio_features[:tempo]} BPM
        Time Signature: 3/4 (confirmed)
        Energy: #{audio_features[:energy]}
        Genre: #{song.genre || 'Unknown'}

        Available 3/4 dances:
        #{three_four_dances}
      PROMPT
    end

    # --- Response parsing / match-type classification ---

    # Extract and classify recommendations from a response JSON object.
    # Returns an array of { dance_name:, confidence:, reasoning:, match_type: }.
    def parse(json, rule_matches:, double_time_matches:)
      rule_match_names = rule_matches.map(&:name)
      double_time_rule_names = double_time_matches.map(&:name)

      (json["recommendations"] || []).map do |d|
        match_type = if d["double_time"] || double_time_rule_names.include?(d["dance_name"])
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

    # Fallback used by refinement mode when the AI call fails.
    def default_recommendations(rule_matches:)
      rule_matches.map do |dance|
        {
          dance_name: dance.name,
          confidence: 0.5,
          reasoning: "Matched by tempo and time signature rules",
          match_type: "tempo_match"
        }
      end
    end

    # --- Helpers ---

    def dance_catalog
      Dance.all.map { |d|
        "#{d.name} (#{d.categories.join(', ')}): #{d.time_signature} time, #{d.min_tempo}-#{d.max_tempo} BPM"
      }.join("\n")
    end
  end
end
