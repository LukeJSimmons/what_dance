class SongAnalysisOrchestrator
  def initialize(song:)
    @song = song
  end

  def call
    return @song if @song.analyzed?

    ActiveRecord::Base.transaction do
      recommendations = ai_estimate_and_recommend
      create_song_dances(supplement_double_time_matches(recommendations)) if recommendations
      @song.update!(analyzed: true, analyzed_at: Time.current)
    end

    @song.reload
  rescue AiRateLimitError
    @song.reload
    raise
  end

  # Re-run dance recommendations with the song's current time_signature (which
  # may have been manually corrected by the user). Assumes tempo, energy, and
  # genre are already set from a prior analysis. Costs one AI call.
  def rematch_dances
    ActiveRecord::Base.transaction do
      @song.song_dances.destroy_all
      result = ai_refine_recommendations
      if result
        create_song_dances(supplement_double_time_matches(result[:recommendations]))
        @song.update!(genre: result[:genre]) if result[:genre].present?
      end
      @song.update!(analyzed_at: Time.current)
    end

    @song.reload
  rescue AiRateLimitError
    @song.reload
    raise
  end

  private

  # Audio features already known — AI call for recommendations only.
  # Used for user-correction flow (song already has tempo/energy/genre).
  def ai_refine_recommendations
    matcher = DanceMatcherService.new(tempo: @song.tempo, time_signature: @song.time_signature)
    rule_matches = matcher.call.to_a
    double_time_matches = matcher.double_time_matches.to_a

    AiAnalysisService.new(song: @song, rule_matches: rule_matches, double_time_matches: double_time_matches).refine_recommendations
  end

  # Single AI call for both audio features and recommendations.
  def ai_estimate_and_recommend
    research_snippets = SongResearchService.new(song: @song).call
    result = AiAnalysisService.new(song: @song, research_snippets: research_snippets).estimate_and_recommend
    return nil unless result

    time_sig_source = result[:gate_corrected] ? "ai_gate_corrected" : "ai_initial"

    @song.update!(
      tempo: result[:audio_features][:tempo],
      time_signature: result[:audio_features][:time_signature],
      energy: result[:audio_features][:energy],
      genre: result[:audio_features][:genre],
      time_signature_reasoning: result[:audio_features][:time_signature_reasoning],
      audio_features_source: "ai_estimated",
      time_signature_source: time_sig_source
    )

    # Classify match types against tempo rules now that we have features
    matcher = DanceMatcherService.new(tempo: @song.tempo, time_signature: @song.time_signature)
    rule_match_names = matcher.call.map(&:name)
    double_time_match_names = matcher.double_time_matches.map(&:name)

    result[:recommendations].map do |rec|
      if rule_match_names.include?(rec[:dance_name])
        rec.merge(match_type: "both")
      elsif double_time_match_names.include?(rec[:dance_name])
        rec.merge(match_type: "double_time")
      else
        rec
      end
    end
  end

  def create_song_dances(recommendations)
    recommendations.each do |rec|
      dance = Dance.find_by(name: rec[:dance_name])
      next unless dance
      next if dance.time_signature_beats != @song.time_signature

      SongDance.find_or_create_by!(song: @song, dance: dance) do |sd|
        sd.match_type = rec[:match_type]
        sd.confidence = rec[:confidence]
        sd.reasoning = rec[:reasoning]
      end
    end
  end

  def supplement_double_time_matches(recommendations)
    return recommendations if @song.tempo.blank?

    matcher = DanceMatcherService.new(tempo: @song.tempo, time_signature: @song.time_signature)
    already_recommended = recommendations.map { |r| r[:dance_name] }

    additions = matcher.double_time_matches
      .reject { |dance| already_recommended.include?(dance.name) }
      .map do |dance|
        {
          dance_name: dance.name,
          confidence: 0.6,
          reasoning: "Matches at double time (~#{(@song.tempo * 2).round} BPM effective)",
          match_type: "double_time"
        }
      end

    recommendations + additions
  end
end
