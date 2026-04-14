require "rails_helper"

RSpec.describe Dance, type: :model do
  describe "validations" do
    subject { build(:dance) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_uniqueness_of(:name) }
    it { is_expected.to validate_presence_of(:time_signature) }
    it { is_expected.to validate_presence_of(:time_signature_beats) }
    it "validates presence of min_tempo" do
      dance = build(:dance, min_tempo: nil, max_tempo: nil)
      dance.valid?
      expect(dance.errors[:min_tempo]).to be_present
    end

    it "validates presence of max_tempo" do
      dance = build(:dance, max_tempo: nil)
      dance.valid?
      expect(dance.errors[:max_tempo]).to be_present
    end

    it "validates that max_tempo is greater than min_tempo" do
      dance = build(:dance, min_tempo: 100, max_tempo: 90)
      expect(dance).not_to be_valid
      expect(dance.errors[:max_tempo]).to include("must be greater than 100")
    end

    it "is valid when max_tempo equals min_tempo + 1" do
      dance = build(:dance, min_tempo: 100, max_tempo: 101)
      expect(dance).to be_valid
    end

    it "is invalid when max_tempo equals min_tempo" do
      dance = build(:dance, min_tempo: 100, max_tempo: 100)
      expect(dance).not_to be_valid
    end
  end

  describe "associations" do
    it { is_expected.to have_many(:song_dances).dependent(:destroy) }
    it { is_expected.to have_many(:songs).through(:song_dances) }
  end

  describe "scopes" do
    describe ".in_category" do
      let!(:smooth_dance) { create(:dance, :waltz) }
      let!(:rhythm_dance) { create(:dance, :cha_cha) }
      let!(:swing_dance)  { create(:dance, :west_coast_swing) }

      it "returns dances matching the given category" do
        expect(Dance.in_category("smooth")).to include(smooth_dance)
        expect(Dance.in_category("smooth")).not_to include(rhythm_dance)
      end

      it "returns dances with multiple categories when one matches" do
        # Cha Cha has ["rhythm", "latin"]
        expect(Dance.in_category("latin")).to include(rhythm_dance)
        expect(Dance.in_category("rhythm")).to include(rhythm_dance)
      end

      it "returns dances with overlapping categories" do
        # West Coast Swing has ["swing", "social"]
        expect(Dance.in_category("swing")).to include(swing_dance)
        expect(Dance.in_category("social")).to include(swing_dance)
      end

      it "returns empty relation when no dances match" do
        expect(Dance.in_category("nonexistent")).to be_empty
      end
    end

    describe ".matching_tempo_and_time_signature" do
      let!(:waltz)   { create(:dance, :waltz) }   # 3/4, 84-96 BPM
      let!(:cha_cha) { create(:dance, :cha_cha) }  # 4/4, 112-128 BPM
      let!(:wcs)     { create(:dance, :west_coast_swing) } # 4/4, 80-130 BPM

      it "returns dances matching both tempo and time signature" do
        results = Dance.matching_tempo_and_time_signature(120, 4)
        expect(results).to include(cha_cha, wcs)
        expect(results).not_to include(waltz)
      end

      it "returns waltz for 3/4 tempo in range" do
        results = Dance.matching_tempo_and_time_signature(90, 3)
        expect(results).to include(waltz)
        expect(results).not_to include(cha_cha)
      end

      it "does not return a dance if tempo is in range but time signature is wrong" do
        # WCS and CHA CHA are 4/4, so querying 3/4 at matching tempo should exclude them
        results = Dance.matching_tempo_and_time_signature(120, 3)
        expect(results).not_to include(cha_cha)
        expect(results).not_to include(wcs)
      end

      it "includes dances at exact min_tempo boundary" do
        results = Dance.matching_tempo_and_time_signature(112, 4) # cha_cha min
        expect(results).to include(cha_cha)
      end

      it "includes dances at exact max_tempo boundary" do
        results = Dance.matching_tempo_and_time_signature(128, 4) # cha_cha max
        expect(results).to include(cha_cha)
      end

      it "does not include dances just outside tempo range" do
        results = Dance.matching_tempo_and_time_signature(111, 4) # just below cha_cha min
        expect(results).not_to include(cha_cha)
      end
    end
  end
end
