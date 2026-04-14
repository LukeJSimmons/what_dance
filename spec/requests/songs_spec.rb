require "rails_helper"

RSpec.describe "Songs", type: :request do
  describe "GET /" do
    it "renders the index page successfully" do
      get root_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /songs/search" do
    context "with a search query" do
      before do
        allow(SpotifySearchService).to receive(:new).and_return(
          instance_double(SpotifySearchService, call: [
            {
              spotify_id: "spotify_abc",
              title: "Test Song",
              artist: "Test Artist",
              album: "Test Album",
              album_art_url: nil,
              spotify_url: "https://open.spotify.com/track/spotify_abc"
            }
          ])
        )
      end

      it "returns a successful response" do
        get search_songs_path, params: { q: "test" }
        expect(response).to have_http_status(:ok)
      end

      it "calls SpotifySearchService with the query" do
        expect(SpotifySearchService).to receive(:new).with(query: "test").and_call_original
        allow_any_instance_of(SpotifySearchService).to receive(:call).and_return([])
        get search_songs_path, params: { q: "test" }
      end

      it "renders the search results partial" do
        get search_songs_path, params: { q: "test" }
        expect(response.body).to include("Test Song")
      end
    end

    context "without a search query" do
      it "returns a successful response" do
        get search_songs_path
        expect(response).to have_http_status(:ok)
      end

      it "does not call SpotifySearchService" do
        expect(SpotifySearchService).not_to receive(:new)
        get search_songs_path
      end
    end
  end

  describe "GET /songs/lookup" do
    context "when song already exists and is analyzed" do
      let!(:song) { create(:song, :analyzed, spotify_id: "existing_track") }

      it "redirects to the song page without re-analyzing" do
        expect(SongAnalysisOrchestrator).not_to receive(:new)
        get lookup_songs_path, params: { spotify_id: "existing_track" }
        expect(response).to redirect_to(song_path(song))
      end
    end

    context "when song exists but is not analyzed" do
      let!(:song) { create(:song, spotify_id: "unanalyzed_track") }
      let(:mock_orchestrator) { instance_double(SongAnalysisOrchestrator) }

      before do
        allow(SongAnalysisOrchestrator).to receive(:new).and_return(mock_orchestrator)
        allow(mock_orchestrator).to receive(:call).and_return(song)
      end

      it "runs the orchestrator and redirects to song page" do
        get lookup_songs_path, params: { spotify_id: "unanalyzed_track" }
        expect(response).to redirect_to(song_path(song))
      end
    end

    context "when song does not exist in the database" do
      let(:mock_track) do
        double("RSpotify::Track",
          id: "new_track_id",
          name: "New Song",
          artists: [double("artist", name: "New Artist")],
          album: double("album", name: "New Album", images: []),
          external_urls: { "spotify" => "https://open.spotify.com/track/new_track_id" }
        )
      end
      let(:mock_orchestrator) { instance_double(SongAnalysisOrchestrator) }

      before do
        allow(RSpotify::Track).to receive(:find).with("new_track_id").and_return(mock_track)
        allow(SongAnalysisOrchestrator).to receive(:new).and_return(mock_orchestrator)
        allow(mock_orchestrator).to receive(:call)
      end

      it "creates a new song and redirects to song page" do
        expect {
          get lookup_songs_path, params: { spotify_id: "new_track_id" }
        }.to change(Song, :count).by(1)

        song = Song.last
        expect(response).to redirect_to(song_path(song))
      end
    end

    context "when no spotify_id is provided" do
      it "redirects to root with an alert" do
        get lookup_songs_path
        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response).to have_http_status(:ok)
      end
    end

    context "when song is not found on Spotify" do
      before do
        allow(RSpotify::Track).to receive(:find).and_return(nil)
      end

      it "redirects to root with an alert" do
        get lookup_songs_path, params: { spotify_id: "nonexistent_id" }
        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "GET /songs/:id" do
    let!(:song) { create(:song, :analyzed) }

    it "renders the song page successfully" do
      get song_path(song)
      expect(response).to have_http_status(:ok)
    end

    context "with associated song_dances" do
      let!(:dance)      { create(:dance, :cha_cha) }
      let!(:song_dance) { create(:song_dance, song: song, dance: dance, confidence: 0.9) }

      it "renders the song page with dance information" do
        get song_path(song)
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Cha Cha")
      end
    end

    context "when song does not exist" do
      it "returns a not found response" do
        get song_path(id: 99999)
        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
