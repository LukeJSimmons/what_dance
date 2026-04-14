class SpotifySearchService
  MAX_RESULTS = 10

  def initialize(query:)
    @query = query
  end

  def call
    return [] if @query.blank?

    tracks = RSpotify::Track.search(@query, limit: MAX_RESULTS)
    tracks.map { |track| format_track(track) }
  rescue RestClient::Exception => e
    body = e.respond_to?(:response) ? e.response.to_s : "(no body)"
    Rails.logger.error "Spotify search failed: #{e.message} | body: #{body} | token_length: #{RSpotify.client_token.to_s.length} | client_id_set: #{ENV['SPOTIFY_CLIENT_ID'].to_s.length > 0}"
    []
  rescue RSpotify::MissingAuthentication => e
    Rails.logger.error "Spotify not authenticated: #{e.message}"
    []
  end

  private

  def format_track(track)
    {
      spotify_id: track.id,
      title: track.name,
      artist: track.artists.map(&:name).join(", "),
      album: track.album&.name,
      album_art_url: track.album&.images&.first&.dig("url"),
      spotify_url: track.external_urls&.dig("spotify")
    }
  end
end
