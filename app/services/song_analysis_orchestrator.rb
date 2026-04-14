class SongAnalysisOrchestrator
  def initialize(song:)
    @song = song
  end

  def call
    return @song if @song.analyzed?

    ActiveRecord::Base.transaction do
      fetch_audio_features
      match_dances
      @song.update!(analyzed: true)
    end

    @song.reload
  end

  private

  def fetch_audio_features
    features = SpotifyAudioFeaturesService.new(spotify_id: @song.spotify_id).call

    if features
      @song.update!(
        tempo: features[:tempo],
        time_signature: features[:time_signature],
        energy: features[:energy],
        audio_features_source: "spotify"
      )
    else
      ai_features = AiAnalysisService.new(song: @song).estimate_audio_features
      if ai_features
        @song.update!(
          tempo: ai_features[:tempo],
          time_signature: ai_features[:time_signature],
          energy: ai_features[:energy],
          audio_features_source: "ai_estimated"
        )
      end
    end
  end

  def match_dances
    return unless @song.tempo.present? && @song.time_signature.present?

    rule_matches = DanceMatcherService.new(
      tempo: @song.tempo,
      time_signature: @song.time_signature
    ).call.to_a

    ai_service = AiAnalysisService.new(song: @song, rule_matches: rule_matches)
    recommendations = ai_service.refine_recommendations

    create_song_dances(recommendations)
  end

  def create_song_dances(recommendations)
    recommendations.each do |rec|
      dance = Dance.find_by(name: rec[:dance_name])
      next unless dance

      SongDance.find_or_create_by!(song: @song, dance: dance) do |sd|
        sd.match_type = rec[:match_type]
        sd.confidence = rec[:confidence]
        sd.reasoning = rec[:reasoning]
      end
    end
  end
end
