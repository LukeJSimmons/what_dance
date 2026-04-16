require "rails_helper"

RSpec.describe SongResearchService, type: :service do
  let(:song) { build(:song, title: "Coming Up Roses", artist: "Kelli O'Hara") }

  subject(:service) { described_class.new(song: song) }

  describe "#call" do
    context "when TAVILY_API_KEY is not set" do
      before { allow(ENV).to receive(:[]).with("TAVILY_API_KEY").and_return(nil) }

      it "returns an empty array without making any HTTP request" do
        expect(service).not_to receive(:instance_variable_get).with(:@conn)
        result = service.call
        expect(result).to eq([])
      end
    end

    context "when TAVILY_API_KEY is present" do
      let(:api_key) { "test_tavily_key" }
      let(:mock_conn) { instance_double(Faraday::Connection) }

      before do
        allow(ENV).to receive(:[]).with("TAVILY_API_KEY").and_return(api_key)
        allow(Faraday).to receive(:new).and_yield(double("builder", response: nil)).and_return(mock_conn)
      end

      context "when Tavily returns results with content" do
        let(:tavily_response) do
          {
            "results" => [
              { "title" => "Coming Up Roses chords", "content" => "Coming Up Roses is in 3/4 waltz time, 90 BPM." },
              { "title" => "Kelli O'Hara discography", "content" => "A beautiful ballad in triple meter." },
              { "title" => "Sheet music", "content" => "Time signature: 3/4. Key: G major." }
            ]
          }.to_json
        end

        before do
          response = instance_double(Faraday::Response, body: tavily_response)
          allow(mock_conn).to receive(:post).and_return(response)
        end

        it "returns an array of content snippets" do
          result = service.call
          expect(result).to be_an(Array)
          expect(result.size).to eq(3)
        end

        it "includes the content from each result" do
          result = service.call
          expect(result.first).to include("3/4 waltz time")
        end

        it "truncates snippets to SNIPPET_MAX_CHARS" do
          long_content = "A" * 500
          long_response = { "results" => [{ "content" => long_content }] }.to_json
          response = instance_double(Faraday::Response, body: long_response)
          allow(mock_conn).to receive(:post).and_return(response)

          result = service.call
          expect(result.first.length).to be <= described_class::SNIPPET_MAX_CHARS + 3 # +3 for "..."
        end
      end

      context "when Tavily returns empty results" do
        before do
          response = instance_double(Faraday::Response, body: { "results" => [] }.to_json)
          allow(mock_conn).to receive(:post).and_return(response)
        end

        it "returns an empty array" do
          expect(service.call).to eq([])
        end
      end

      context "when the HTTP request fails" do
        before do
          allow(mock_conn).to receive(:post).and_raise(Faraday::Error, "connection failed")
        end

        it "returns an empty array without raising" do
          expect { service.call }.not_to raise_error
          expect(service.call).to eq([])
        end
      end

      it "sends the correct search query" do
        response = instance_double(Faraday::Response, body: { "results" => [] }.to_json)
        allow(mock_conn).to receive(:post) do |_url, &block|
          req = double("request", headers: {}, body: nil)
          allow(req).to receive(:headers).and_return({})
          allow(req).to receive(:body=) do |body|
            parsed = JSON.parse(body)
            expect(parsed["query"]).to include("Coming Up Roses")
            expect(parsed["query"]).to include("Kelli O'Hara")
            expect(parsed["max_results"]).to eq(described_class::MAX_SNIPPETS)
          end
          block.call(req)
          response
        end
        service.call
      end
    end
  end
end
