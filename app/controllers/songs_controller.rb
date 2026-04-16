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
    all_song_dances = @song.song_dances.includes(:dance).order(confidence: :desc)

    @available_categories = all_song_dances.flat_map { |sd| sd.dance.categories }.uniq
    default_category = all_song_dances.first&.dance&.categories&.first
    @category_filter = params[:category].presence || default_category

    @song_dances = if @category_filter.present? && @category_filter != "all"
      all_song_dances.select { |sd| sd.dance.categories.include?(@category_filter) }
    else
      all_song_dances
    end
  end

  def reanalyze
    @song = Song.find(params[:id])
    @song.update!(analyzed: false, tempo: nil, time_signature: nil, energy: nil, audio_features_source: "pending", time_signature_source: "ai_initial", time_signature_reasoning: nil)
    @song.song_dances.destroy_all
    SongAnalysisOrchestrator.new(song: @song).call
    redirect_to song_path(@song), notice: "Song analysis updated"
  rescue AiRateLimitError => e
    redirect_to song_path(@song), alert: ai_rate_limit_message(e)
  end

  def correct_time_signature
    @song = Song.find(params[:id])
    time_sig = params[:time_signature].to_i
    return redirect_to song_path(@song), alert: "Invalid time signature" unless [3, 4].include?(time_sig)

    @song.update!(time_signature: time_sig, time_signature_source: "user_corrected")
    SongAnalysisOrchestrator.new(song: @song).rematch_dances
    redirect_to song_path(@song), notice: "Time signature corrected — dances updated"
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
