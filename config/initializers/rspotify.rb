begin
  RSpotify.authenticate(
    ENV.fetch("SPOTIFY_CLIENT_ID", ""),
    ENV.fetch("SPOTIFY_CLIENT_SECRET", "")
  )
rescue StandardError => e
  Rails.logger.warn "RSpotify authentication failed: #{e.message}. Spotify features will be unavailable."
end
