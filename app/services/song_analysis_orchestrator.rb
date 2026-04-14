class SongAnalysisOrchestrator
  def initialize(song:)
    @song = song
  end

  def call
    return @song if @song.analyzed?

    ActiveRecord::Base.transaction do
      if (spotify_features = SpotifyAudioFeaturesService.new(spotify_id: @song.spotify_id).call)
        apply_audio_features(spotify_features, source: "spotify")
        refine_result = ai_refine_recommendations
        @song.update!(genre: refine_result[:genre]) if refine_result[:genre].present?
        recommendations = refine_result[:recommendations]
      else
        recommendations = ai_estimate_and_recommend
      end

      create_song_dances(recommendations) if recommendations
      @song.update!(analyzed: true, analyzed_at: Time.current)
    end

    @song.reload
  rescue AiRateLimitError
    @song.reload
    raise
  end

  private

  def apply_audio_features(features, source:)
    @song.update!(
      tempo: features[:tempo],
      time_signature: features[:time_signature],
      energy: features[:energy],
      audio_features_source: source
    )
  end

  # External audio features available — AI call for recommendations only.
  def ai_refine_recommendations
    rule_matches = DanceMatcherService.new(
      tempo: @song.tempo,
      time_signature: @song.time_signature
    ).call.to_a

    AiAnalysisService.new(song: @song, rule_matches: rule_matches).refine_recommendations
  end

  # No external features — single AI call for both audio features and recommendations.
  def ai_estimate_and_recommend
    result = AiAnalysisService.new(song: @song).estimate_and_recommend
    return nil unless result

    @song.update!(
      tempo: result[:audio_features][:tempo],
      time_signature: result[:audio_features][:time_signature],
      energy: result[:audio_features][:energy],
      genre: result[:audio_features][:genre],
      audio_features_source: "ai_estimated"
    )

    # Classify match types against tempo rules now that we have features
    rule_match_names = DanceMatcherService.new(
      tempo: @song.tempo,
      time_signature: @song.time_signature
    ).call.map(&:name)

    result[:recommendations].map do |rec|
      rec.merge(match_type: rule_match_names.include?(rec[:dance_name]) ? "both" : rec[:match_type])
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
end
