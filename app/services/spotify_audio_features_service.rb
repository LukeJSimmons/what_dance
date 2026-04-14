class SpotifyAudioFeaturesService
  def initialize(spotify_id:)
    @spotify_id = spotify_id
  end

  def call
    features = RSpotify::AudioFeatures.find(@spotify_id)
    return nil unless features

    {
      tempo: features.tempo,
      time_signature: features.time_signature,
      energy: features.energy
    }
  rescue RestClient::Exception, RSpotify::MissingAuthentication, NoMethodError => e
    Rails.logger.warn "Spotify audio features unavailable for #{@spotify_id}: #{e.message}"
    nil
  end
end
