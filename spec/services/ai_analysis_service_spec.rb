require "rails_helper"

RSpec.describe AiAnalysisService, type: :service do
  let(:song) { create(:song, title: "Thriller", artist: "Michael Jackson", album: "Thriller") }
  let(:mock_client) { instance_double(Anthropic::Client) }
  let(:mock_messages) { double("messages") }

  before do
    allow(Anthropic::Client).to receive(:new).and_return(mock_client)
    allow(mock_client).to receive(:messages).and_return(mock_messages)
  end

  def stub_claude_response(text)
    response_content = double("content", text: text)
    response = double("response", content: [response_content])
    allow(mock_messages).to receive(:create).and_return(response)
  end

  describe "#estimate_audio_features" do
    context "when Claude returns valid JSON" do
      before do
        stub_claude_response('{"tempo": 118.5, "time_signature": 4, "energy": 0.8}')
      end

      it "returns a hash with tempo, time_signature, and energy" do
        service = described_class.new(song: song)
        result = service.estimate_audio_features

        expect(result).to be_a(Hash)
        expect(result[:tempo]).to eq(118.5)
        expect(result[:time_signature]).to eq(4)
        expect(result[:energy]).to eq(0.8)
      end

      it "converts tempo to float" do
        stub_claude_response('{"tempo": 120, "time_signature": 4, "energy": 0.7}')
        result = described_class.new(song: song).estimate_audio_features
        expect(result[:tempo]).to be_a(Float)
      end

      it "converts time_signature to integer" do
        result = described_class.new(song: song).estimate_audio_features
        expect(result[:time_signature]).to be_an(Integer)
      end
    end

    context "when Claude returns invalid JSON" do
      before do
        stub_claude_response("Sorry, I cannot determine this.")
      end

      it "returns nil" do
        result = described_class.new(song: song).estimate_audio_features
        expect(result).to be_nil
      end
    end

    context "when Claude returns blank response" do
      before do
        stub_claude_response("")
      end

      it "returns nil" do
        result = described_class.new(song: song).estimate_audio_features
        expect(result).to be_nil
      end
    end

    context "when the API raises an error" do
      before do
        allow(mock_messages).to receive(:create).and_raise(StandardError, "API connection failed")
      end

      it "returns nil" do
        result = described_class.new(song: song).estimate_audio_features
        expect(result).to be_nil
      end

      it "does not raise an error" do
        expect {
          described_class.new(song: song).estimate_audio_features
        }.not_to raise_error
      end
    end
  end

  describe "#refine_recommendations" do
    let!(:cha_cha)  { create(:dance, :cha_cha) }
    let!(:waltz)    { create(:dance, :waltz) }
    let(:analyzed_song) { create(:song, :analyzed, title: "Test", artist: "Artist") }

    context "when Claude returns valid recommendation JSON" do
      before do
        stub_claude_response(
          '[{"dance_name": "Cha Cha", "confidence": 0.9, "reasoning": "Perfect tempo for cha cha"}, ' \
          '{"dance_name": "Waltz", "confidence": 0.7, "reasoning": "Good 3/4 feel"}]'
        )
      end

      it "returns an array of recommendation hashes" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        expect(result).to be_an(Array)
        expect(result.length).to eq(2)
      end

      it "includes dance_name, confidence, reasoning, and match_type" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        cha_cha_rec = result.find { |r| r[:dance_name] == "Cha Cha" }
        expect(cha_cha_rec).to include(
          dance_name: "Cha Cha",
          confidence: 0.9,
          reasoning: "Perfect tempo for cha cha"
        )
      end

      it "sets match_type to 'both' for dances in rule_matches" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        cha_cha_rec = result.find { |r| r[:dance_name] == "Cha Cha" }
        expect(cha_cha_rec[:match_type]).to eq("both")
      end

      it "sets match_type to 'ai_recommended' for dances not in rule_matches" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        waltz_rec = result.find { |r| r[:dance_name] == "Waltz" }
        expect(waltz_rec[:match_type]).to eq("ai_recommended")
      end

      it "clamps confidence to 0.0-1.0 range" do
        stub_claude_response(
          '[{"dance_name": "Cha Cha", "confidence": 1.5, "reasoning": "Over 100%"}]'
        )
        service = described_class.new(song: analyzed_song, rule_matches: [])
        result = service.refine_recommendations
        expect(result.first[:confidence]).to eq(1.0)
      end
    end

    context "when Claude returns invalid JSON" do
      before do
        stub_claude_response("I recommend cha cha, it has a great beat!")
      end

      it "falls back to default recommendations from rule_matches" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        expect(result.length).to eq(1)
        expect(result.first[:dance_name]).to eq("Cha Cha")
        expect(result.first[:match_type]).to eq("tempo_match")
        expect(result.first[:confidence]).to eq(0.5)
      end
    end

    context "when the API raises an error" do
      before do
        allow(mock_messages).to receive(:create).and_raise(StandardError, "Network error")
      end

      it "falls back to default recommendations from rule_matches" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        expect(result.length).to eq(1)
        expect(result.first[:dance_name]).to eq("Cha Cha")
        expect(result.first[:match_type]).to eq("tempo_match")
        expect(result.first[:reasoning]).to eq("Matched by tempo and time signature rules")
      end

      it "returns empty array when no rule_matches provided" do
        service = described_class.new(song: analyzed_song, rule_matches: [])
        result = service.refine_recommendations
        expect(result).to eq([])
      end

      it "does not raise an error" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        expect { service.refine_recommendations }.not_to raise_error
      end
    end

    context "when Claude returns blank response" do
      before do
        stub_claude_response("")
      end

      it "falls back to default recommendations" do
        service = described_class.new(song: analyzed_song, rule_matches: [cha_cha])
        result = service.refine_recommendations

        expect(result.first[:dance_name]).to eq("Cha Cha")
        expect(result.first[:match_type]).to eq("tempo_match")
      end
    end
  end
end
