module Ai
  # Owns the "song details" side of the AI prompt: estimating tempo,
  # time signature, energy, and genre — plus the 3/4 time-signature gate
  # that verifies 4/4 results for non-Latin genres.
  #
  # Edit this file to change anything about HOW the AI is asked to
  # identify song details, without affecting dance recommendations.
  module SongDetailsPrompt
    # Genres where 3/4 is effectively nonexistent — skip the gate entirely
    # to avoid spurious 4/4 → 3/4 flips. Deliberately omits genres that have
    # real 3/4 representatives (jazz, classical, country, folk, gospel, pop,
    # rock, r&b, soul).
    NEVER_THREE_FOUR_GENRES = [
      "latin", "salsa", "bachata", "cumbia", "merengue", "flamenco",
      "reggaeton", "bolero", "mambo", "tango",
      "disco", "funk",
      "hip-hop", "hiphop", "rap", "trap",
      "edm", "electronic", "house", "techno", "trance", "dubstep", "drum and bass",
      "reggae", "ska",
      "metal", "punk"
    ].freeze

    module_function

    # --- Combined prompt contributions (used when audio features are unknown) ---

    # JSON schema fragment for the combined response — the `audio_features` object.
    def combined_schema_fragment
      <<~JSON.chomp
        "audio_features": {
          "tempo_reasoning": "<State whether you know this specific song's BPM from training data. If yes, give the known value. If not, explain what genre/energy cues you are using to estimate.>",
          "time_signature_reasoning": "<First: state whether you have direct training-data knowledge of this song's time signature. If yes, state what you know. If estimating, explain your reasoning from artist pattern or genre — not from emotional feel.>",
          "tempo": <number>,
          "time_signature": <integer>,
          "energy": <float 0.0-1.0>,
          "genre": "<primary music genre as a short lowercase string, e.g. 'latin pop', 'jazz', 'rock', 'r&b', 'country'>"
        }
      JSON
    end

    # Rules the AI should follow when estimating song details.
    def combined_system_rules
      <<~TEXT
        TIME SIGNATURE — follow this reasoning order exactly, writing time_signature_reasoning first:
        1. DIRECT KNOWLEDGE: Does your training data tell you the time signature of this specific song? If yes, state that knowledge explicitly and use it. Trust known facts over any reasoning below.
        2. ARTIST PATTERN: If uncertain, does this artist have a known writing style? (e.g. a songwriter known for waltzes). State it.
        3. GENRE FALLBACK: Only if you have no direct knowledge, reason from genre — but default hard to 4/4.
        - 4/4 is the overwhelming default for nearly all popular music. When in genuine doubt: 4.
        - 3/4 requires THREE true beats per bar — not a swaying emotional feel. "Slow and soulful" does NOT mean 3/4. "Jazzy triplet feel" does NOT mean 3/4.
        - Do NOT reason from a song's emotional quality, tempo, or perceived "feel". These are poor predictors.
        - Confirmed 3/4 examples: "My Favorite Things", "Moon River", "Come Away with Me" (Norah Jones), "Lose Control" (Teddy Swims).
        - Spanish and Latin songs are almost always 4/4 or 2/4 — not 3/4.

        TEMPO — write tempo_reasoning first:
        - If you have specific knowledge of this song's actual BPM from training data, use it exactly.
        - If you are estimating, anchor to genre: slow ballad 60-80, mid-tempo pop/R&B 90-110, uptempo pop 115-130, fast dance/Latin 130-160, very fast 160+.
        - Do not round to a suspiciously "clean" number (120, 100, 80) unless that is genuinely the tempo — most songs land on irregular values like 94.5 or 118.2.

        Audio-feature value rules:
        - tempo: beats per minute (e.g., 120.0)
        - energy: 0.0 (very calm) to 1.0 (very energetic)
      TEXT
    end

    # User-prompt fragment identifying the song under analysis.
    # Optionally includes web-search snippets when provided — these give the AI
    # factual grounding for songs it may not have in its training data.
    def combined_user_fragment(song, research_snippets: [])
      base = <<~TEXT.chomp
        Song: "#{song.title}" by #{song.artist}
        Album: #{song.album || 'Unknown'}
        Genre: #{song.genre || 'Unknown'}
      TEXT

      return base if research_snippets.blank?

      research_section = <<~TEXT

        Web research about this song (use this to inform your time signature and tempo/BPM determination):
        #{research_snippets.map.with_index(1) { |s, i| "#{i}. #{s}" }.join("\n")}
      TEXT

      base + research_section
    end

    # Extract the audio_features portion of a combined AI response.
    # Returns { tempo:, time_signature:, energy:, genre:, time_signature_reasoning: } or nil.
    def parse(json)
      features = json["audio_features"]
      return nil unless features

      {
        tempo: features["tempo"].to_f,
        time_signature: features["time_signature"].to_i,
        energy: features["energy"].to_f,
        genre: features["genre"].presence,
        time_signature_reasoning: features["time_signature_reasoning"].presence
      }
    end

    # True when the genre is one where 3/4 is effectively nonexistent —
    # gate is skipped for these to avoid spurious flips.
    def never_three_four_genre?(genre)
      return false unless genre.present?
      NEVER_THREE_FOUR_GENRES.any? { |g| genre.downcase.include?(g) }
    end

    # --- 3/4 time-signature gate ---
    #
    # The combined prompt's built-in tendency to default to 4/4 misses some
    # true 3/4 waltzes. This gate re-challenges any 4/4 verdict from the
    # initial call (for non-Latin songs) with a prompt focused narrowly on
    # triple meter. Returns the corrected time_signature integer (3 or 4).

    def gate_system_prompt
      <<~PROMPT
        You are a music theory specialist. Your only task: confirm whether a song is in 3/4 waltz time or 4/4.

        Respond ONLY with valid JSON: {"time_signature": 3, "reasoning": "<one sentence>"} or {"time_signature": 4, "reasoning": "<one sentence>"}

        4/4 is the default for most popular music. Output 3 only for songs with a genuine, continuous ONE-two-three pattern — three true beats per bar where beat 1 is clearly accented.

        Known 3/4 songs — if the song matches one of these, output 3:
        - "Moon River"
        - "My Favorite Things"
        - "Lose Control" by Teddy Swims
        - "Can't Help Falling in Love" by Elvis Presley
        - "Come Away with Me" by Norah Jones

        Known 4/4 songs with a lilting or triplet feel — do NOT flip these to 3/4:
        - "If I Didn't Have You" from Monsters Inc by Randy Newman — big-band jazz swing, 4/4

        KEY DISTINCTION — swing triplets vs waltz meter:
        - A waltz has THREE true beats per bar (ONE-two-three), where beat 1 is strongly accented.
        - Jazz swing and shuffle have FOUR beats per bar with triplet subdivisions inside each beat.
        - "Come Away with Me" (Norah Jones) is a waltz: three beats, gentle lilt on every bar.
        - "If I Didn't Have You" (Monsters Inc) is swing: four beats, syncopated triplet swing feel.
        - Bossa nova and samba — syncopated but 4/4. Gospel 6/8 — compound but not 3/4 waltz.

        If you are not certain the song has three beats per bar, output 4.
      PROMPT
    end

    def gate_user_prompt(song)
      <<~PROMPT
        Check the time signature of "#{song.title}" by #{song.artist} (#{song.genre || 'genre unknown'}).

        First: does your training data tell you the actual time signature of this specific song? If you know it directly, state that.
        Then: does this song have an unmistakable ONE-two-three waltz accent on every bar, or is it 4/4?
        Apply the guidance above carefully. When in doubt, 4/4.
      PROMPT
    end
  end
end
