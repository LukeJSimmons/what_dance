class SongsController < ApplicationController
  def index
    @recent_songs = Song.where.not(analyzed_at: nil).order(analyzed_at: :desc).limit(5)
  end

  def search
    @results = if params[:q].present?
      SpotifySearchService.new(query: params[:q]).call
    else
      []
    end

    render partial: "songs/search_results", locals: { results: @results }
  end

  def lookup
    spotify_id = params[:spotify_id]
    return redirect_to root_path, alert: "No song specified" unless spotify_id.present?

    @song = Song.find_by(spotify_id: spotify_id)

    unless @song
      track_data = find_track_from_spotify(spotify_id)
      return redirect_to root_path, alert: "Song not found" unless track_data

      @song = Song.create!(
        spotify_id: track_data[:spotify_id],
        title: track_data[:title],
        artist: track_data[:artist],
        album: track_data[:album],
        album_art_url: track_data[:album_art_url],
        spotify_url: track_data[:spotify_url]
      )
    end

    unless @song.analyzed?
      begin
        SongAnalysisOrchestrator.new(song: @song).call
      rescue AiRateLimitError => e
        flash[:alert] = ai_rate_limit_message(e)
      end
    end

    redirect_to song_path(@song)
  end

  def show
    @song = Song.find(params[:id])
    @song_dances = @song.song_dances.includes(:dance).order(confidence: :desc)
  end

  def reanalyze
    @song = Song.find(params[:id])
    @song.update!(analyzed: false, tempo: nil, time_signature: nil, energy: nil, audio_features_source: "pending")
    @song.song_dances.destroy_all
    SongAnalysisOrchestrator.new(song: @song).call
    redirect_to song_path(@song), notice: "Song analysis updated"
  rescue AiRateLimitError => e
    redirect_to song_path(@song), alert: ai_rate_limit_message(e)
  end

  private

  def ai_rate_limit_message(error = nil)
    wait = error&.retry_after ? "retry in #{error.retry_after}" : "try again shortly"
    "AI analysis is temporarily rate limited — #{wait}. Dance recommendations could not be generated."
  end

  def find_track_from_spotify(spotify_id)
    track = RSpotify::Track.find(spotify_id)
    return nil unless track

    {
      spotify_id: track.id,
      title: track.name,
      artist: track.artists.map(&:name).join(", "),
      album: track.album&.name,
      album_art_url: track.album&.images&.first&.dig("url"),
      spotify_url: track.external_urls&.dig("spotify")
    }
  rescue RestClient::Exception => e
    Rails.logger.error "Failed to fetch track #{spotify_id}: #{e.message}"
    nil
  end
end
