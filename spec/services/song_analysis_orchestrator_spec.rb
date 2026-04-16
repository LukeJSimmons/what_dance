require "rails_helper"

RSpec.describe SongAnalysisOrchestrator, type: :service do
  let!(:cha_cha) { create(:dance, :cha_cha) }  # 4/4, 112-128 BPM
  let!(:wcs)     { create(:dance, :west_coast_swing) } # 4/4, 80-130 BPM

  let(:mock_ai_service) { instance_double(AiAnalysisService) }

  before do
    allow(AiAnalysisService).to receive(:new).and_return(mock_ai_service)
  end

  describe "#call" do
    context "when the song is already analyzed" do
      let(:song) { create(:song, :analyzed) }

      it "returns the song without re-analyzing" do
        expect(mock_ai_service).not_to receive(:estimate_and_recommend)
        result = described_class.new(song: song).call
        expect(result).to eq(song)
      end

      it "does not create new song_dances" do
        expect {
          described_class.new(song: song).call
        }.not_to change(SongDance, :count)
      end
    end

    context "full pipeline via AI" do
      let(:song) { create(:song) }

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 118.0, time_signature: 4, energy: 0.6, genre: "pop" },
          recommendations: [
            { dance_name: "Cha Cha", confidence: 0.7, reasoning: "AI estimated", match_type: "ai_recommended" }
          ],
          gate_corrected: false
        })
      end

      it "calls estimate_and_recommend" do
        expect(mock_ai_service).to receive(:estimate_and_recommend)
        described_class.new(song: song).call
      end

      it "updates song with AI-estimated audio features" do
        described_class.new(song: song).call
        song.reload

        expect(song.tempo).to eq(118.0)
        expect(song.time_signature).to eq(4)
        expect(song.energy).to eq(0.6)
        expect(song.audio_features_source).to eq("ai_estimated")
      end

      it "sets time_signature_source to ai_initial when gate did not correct" do
        described_class.new(song: song).call
        expect(song.reload.time_signature_source).to eq("ai_initial")
      end

      it "marks the song as analyzed" do
        described_class.new(song: song).call
        expect(song.reload.analyzed).to be true
      end

      it "creates SongDance records via AI recommendations" do
        expect {
          described_class.new(song: song).call
        }.to change(SongDance, :count).by(1)
      end

      it "saves the AI-returned genre on the song" do
        described_class.new(song: song).call
        expect(song.reload.genre).to eq("pop")
      end
    end

    context "when the gate corrected the time signature" do
      let(:song) { create(:song) }

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 80.0, time_signature: 3, energy: 0.4, genre: "jazz" },
          recommendations: [],
          gate_corrected: true
        })
      end

      it "sets time_signature_source to ai_gate_corrected" do
        described_class.new(song: song).call
        expect(song.reload.time_signature_source).to eq("ai_gate_corrected")
      end
    end

    context "when AI returns nil" do
      let(:song) { create(:song) }

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return(nil)
      end

      it "marks the song as analyzed even with no features" do
        described_class.new(song: song).call
        expect(song.reload.analyzed).to be true
      end

      it "does not create any SongDance records" do
        expect {
          described_class.new(song: song).call
        }.not_to change(SongDance, :count)
      end
    end

    context "when AI recommends a double-time dance" do
      let(:song) { create(:song) }
      let!(:salsa) { create(:dance, name: "Salsa", min_tempo: 160, max_tempo: 220, time_signature: "4/4", time_signature_beats: 4) }

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 90.0, time_signature: 4, energy: 0.7, genre: "latin pop" },
          recommendations: [{ dance_name: "Salsa", confidence: 0.75, reasoning: "Works at double time ~180 BPM", match_type: "double_time" }],
          gate_corrected: false
        })
      end

      it "creates a SongDance record for the double-time dance" do
        expect {
          described_class.new(song: song).call
        }.to change(SongDance, :count).by(1)
      end

      it "stores match_type as 'double_time' on the SongDance" do
        described_class.new(song: song).call
        expect(song.song_dances.first.match_type).to eq("double_time")
      end
    end

    context "when AI recommendation contains a dance not in the database" do
      let(:song) { create(:song) }

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 120.0, time_signature: 4, energy: 0.8, genre: "pop" },
          recommendations: [{ dance_name: "NonexistentDance", confidence: 0.9, reasoning: "Made up dance", match_type: "ai_recommended" }],
          gate_corrected: false
        })
      end

      it "skips creating SongDance for nonexistent dances" do
        expect {
          described_class.new(song: song).call
        }.not_to change(SongDance, :count)
      end

      it "still marks the song as analyzed" do
        described_class.new(song: song).call
        expect(song.reload.analyzed).to be true
      end
    end

    context "when AI does not recommend a double-time dance but rule engine finds one" do
      let(:song) { create(:song) }
      let!(:salsa) { create(:dance, :salsa) }  # 4/4, 160-220 BPM; 96 * 2 = 192 fits

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 96.0, time_signature: 4, energy: 0.5, genre: "latin pop" },
          recommendations: [
            { dance_name: "Cha Cha", confidence: 0.85, reasoning: "Good fit", match_type: "ai_recommended" }
          ],
          gate_corrected: false
        })
      end

      it "automatically adds the double-time rule match" do
        described_class.new(song: song).call
        song_dance = song.reload.song_dances.find_by(dance: salsa)
        expect(song_dance).to be_present
        expect(song_dance.match_type).to eq("double_time")
      end

      it "preserves the AI recommendations alongside the supplemented dance" do
        described_class.new(song: song).call
        match_types = song.reload.song_dances.pluck(:match_type)
        expect(match_types).to include("ai_recommended", "double_time")
      end
    end

    context "when AI fallback classifies a double-time dance via rule match" do
      let(:song) { create(:song) }
      let!(:salsa) { create(:dance, :salsa) }  # 4/4, 160-220 BPM

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 96.0, time_signature: 4, energy: 0.7, genre: "latin pop" },
          recommendations: [
            { dance_name: "Salsa", confidence: 0.8, reasoning: "Great beat", match_type: "ai_recommended" }
          ],
          gate_corrected: false
        })
      end

      it "upgrades match_type to 'double_time' for dances that match at doubled tempo" do
        described_class.new(song: song).call
        song_dance = song.reload.song_dances.find_by(dance: salsa)
        expect(song_dance).to be_present
        expect(song_dance.match_type).to eq("double_time")
      end
    end

    context "when called multiple times on the same song" do
      let(:song) { create(:song) }

      before do
        allow(mock_ai_service).to receive(:estimate_and_recommend).and_return({
          audio_features: { tempo: 120.0, time_signature: 4, energy: 0.8, genre: "pop" },
          recommendations: [{ dance_name: "Cha Cha", confidence: 0.9, reasoning: "Good tempo", match_type: "both" }],
          gate_corrected: false
        })
      end

      it "does not duplicate SongDance records on re-analysis" do
        described_class.new(song: song).call
        expect {
          described_class.new(song: song).call
        }.not_to change(SongDance, :count)
      end
    end
  end

  describe "#rematch_dances" do
    let!(:waltz) { create(:dance, :waltz) }  # 3/4, 84-96 BPM
    let(:song) do
      create(:song,
        tempo: 90.0,
        time_signature: 3,
        energy: 0.4,
        genre: "jazz",
        audio_features_source: "ai_estimated",
        time_signature_source: "user_corrected",
        analyzed: true,
        analyzed_at: 1.hour.ago)
    end

    before do
      allow(mock_ai_service).to receive(:refine_recommendations).and_return({
        genre: "jazz",
        recommendations: [{ dance_name: "Waltz", confidence: 0.85, reasoning: "Gentle 3/4 jazz feel", match_type: "ai_recommended" }]
      })
    end

    it "destroys existing song_dances before re-matching" do
      existing = create(:song_dance, song: song, dance: cha_cha)
      described_class.new(song: song).rematch_dances
      expect(SongDance.exists?(existing.id)).to be false
    end

    it "creates new song_dances for the corrected time signature" do
      described_class.new(song: song).rematch_dances
      expect(song.reload.song_dances.map { |sd| sd.dance.name }).to include("Waltz")
    end

    it "preserves time_signature_source as user_corrected" do
      described_class.new(song: song).rematch_dances
      expect(song.reload.time_signature_source).to eq("user_corrected")
    end

    it "preserves audio_features_source" do
      described_class.new(song: song).rematch_dances
      expect(song.reload.audio_features_source).to eq("ai_estimated")
    end

    it "updates analyzed_at" do
      old_time = song.analyzed_at
      described_class.new(song: song).rematch_dances
      expect(song.reload.analyzed_at).to be > old_time
    end
  end
end
