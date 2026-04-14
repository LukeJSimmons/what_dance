require "rails_helper"

RSpec.describe SpotifySearchService, type: :service do
  describe "#call" do
    let(:mock_track) do
      double("RSpotify::Track",
        id: "spotify123",
        name: "Test Song",
        artists: [double("artist", name: "Test Artist")],
        album: double("album",
          name: "Test Album",
          images: [{ "url" => "https://example.com/image.jpg" }]
        ),
        external_urls: { "spotify" => "https://open.spotify.com/track/spotify123" }
      )
    end

    context "with a valid query" do
      before do
        allow(RSpotify::Track).to receive(:search).with("Test Song", limit: 10).and_return([mock_track])
      end

      it "returns formatted track results" do
        results = described_class.new(query: "Test Song").call
        expect(results).to be_an(Array)
        expect(results.length).to eq(1)
      end

      it "formats each track with required fields" do
        result = described_class.new(query: "Test Song").call.first
        expect(result[:spotify_id]).to eq("spotify123")
        expect(result[:title]).to eq("Test Song")
        expect(result[:artist]).to eq("Test Artist")
        expect(result[:album]).to eq("Test Album")
        expect(result[:album_art_url]).to eq("https://example.com/image.jpg")
        expect(result[:spotify_url]).to eq("https://open.spotify.com/track/spotify123")
      end

      it "joins multiple artists with a comma" do
        multi_artist_track = double("RSpotify::Track",
          id: "spotify456",
          name: "Collab Song",
          artists: [
            double("artist", name: "Artist One"),
            double("artist", name: "Artist Two")
          ],
          album: double("album", name: "Collab Album", images: []),
          external_urls: {}
        )
        allow(RSpotify::Track).to receive(:search).and_return([multi_artist_track])

        result = described_class.new(query: "Collab Song").call.first
        expect(result[:artist]).to eq("Artist One, Artist Two")
      end
    end

    context "with a blank query" do
      it "returns empty array for nil query" do
        results = described_class.new(query: nil).call
        expect(results).to eq([])
      end

      it "returns empty array for empty string query" do
        results = described_class.new(query: "").call
        expect(results).to eq([])
      end

      it "returns empty array for whitespace-only query" do
        results = described_class.new(query: "   ").call
        expect(results).to eq([])
      end

      it "does not call the Spotify API for blank queries" do
        expect(RSpotify::Track).not_to receive(:search)
        described_class.new(query: "").call
      end
    end

    context "when Spotify API raises a RestClient exception" do
      before do
        allow(RSpotify::Track).to receive(:search).and_raise(RestClient::Exception.new)
      end

      it "returns an empty array" do
        results = described_class.new(query: "Test Song").call
        expect(results).to eq([])
      end

      it "does not raise an error" do
        expect { described_class.new(query: "Test Song").call }.not_to raise_error
      end
    end

    context "when Spotify API raises MissingAuthentication" do
      before do
        allow(RSpotify::Track).to receive(:search).and_raise(RSpotify::MissingAuthentication)
      end

      it "returns an empty array" do
        results = described_class.new(query: "Test Song").call
        expect(results).to eq([])
      end

      it "does not raise an error" do
        expect { described_class.new(query: "Test Song").call }.not_to raise_error
      end
    end

    context "when no tracks are found" do
      before do
        allow(RSpotify::Track).to receive(:search).and_return([])
      end

      it "returns an empty array" do
        results = described_class.new(query: "Very Obscure Song").call
        expect(results).to eq([])
      end
    end
  end
end
