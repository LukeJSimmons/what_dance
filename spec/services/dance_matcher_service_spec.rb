require "rails_helper"

RSpec.describe DanceMatcherService, type: :service do
  describe "#call" do
    let!(:waltz)   { create(:dance, :waltz) }         # 3/4, 84-96 BPM
    let!(:cha_cha) { create(:dance, :cha_cha) }        # 4/4, 112-128 BPM
    let!(:wcs)     { create(:dance, :west_coast_swing) } # 4/4, 80-130 BPM

    context "when tempo and time signature match a dance" do
      it "returns dances matching both tempo and time signature" do
        results = described_class.new(tempo: 120, time_signature: 4).call
        expect(results).to include(cha_cha, wcs)
        expect(results).not_to include(waltz)
      end

      it "returns waltz for 3/4 time and tempo in waltz range" do
        results = described_class.new(tempo: 90, time_signature: 3).call
        expect(results).to include(waltz)
        expect(results).not_to include(cha_cha, wcs)
      end
    end

    context "boundary conditions" do
      it "returns dance when tempo is exactly at min_tempo" do
        results = described_class.new(tempo: 112, time_signature: 4).call
        expect(results).to include(cha_cha)
      end

      it "returns dance when tempo is exactly at max_tempo" do
        results = described_class.new(tempo: 128, time_signature: 4).call
        expect(results).to include(cha_cha)
      end

      it "does not return dance when tempo is one below min_tempo" do
        results = described_class.new(tempo: 111, time_signature: 4).call
        expect(results).not_to include(cha_cha)
      end

      it "does not return dance when tempo is one above max_tempo" do
        results = described_class.new(tempo: 129, time_signature: 4).call
        expect(results).not_to include(cha_cha)
      end

      it "returns dance at waltz min_tempo boundary" do
        results = described_class.new(tempo: 84, time_signature: 3).call
        expect(results).to include(waltz)
      end

      it "returns dance at waltz max_tempo boundary" do
        results = described_class.new(tempo: 96, time_signature: 3).call
        expect(results).to include(waltz)
      end
    end

    context "when no dances match" do
      it "returns empty when tempo is out of range for all dances" do
        results = described_class.new(tempo: 50, time_signature: 4).call
        expect(results).to be_empty
      end

      it "returns empty when time signature matches no dances" do
        results = described_class.new(tempo: 120, time_signature: 5).call
        expect(results).to be_empty
      end
    end

    context "when tempo is zero" do
      it "returns empty relation" do
        results = described_class.new(tempo: 0, time_signature: 4).call
        expect(results).to be_empty
      end
    end

    context "when time_signature is zero" do
      it "returns empty relation" do
        results = described_class.new(tempo: 120, time_signature: 0).call
        expect(results).to be_empty
      end
    end

    context "when both tempo and time_signature are zero" do
      it "returns empty relation" do
        results = described_class.new(tempo: 0, time_signature: 0).call
        expect(results).to be_empty
      end
    end

    context "time signature filtering" do
      it "does not return 4/4 dances when time_signature is 3" do
        results = described_class.new(tempo: 120, time_signature: 3).call
        expect(results).not_to include(cha_cha)
        expect(results).not_to include(wcs)
      end

      it "does not return 3/4 dances when time_signature is 4" do
        results = described_class.new(tempo: 90, time_signature: 4).call
        expect(results).not_to include(waltz)
      end

      it "returns only dances with correct time signature even if tempo is in range" do
        # WCS has range 80-130 which overlaps with waltz range 84-96
        # but at 4/4 it should not return waltz
        results = described_class.new(tempo: 90, time_signature: 4).call
        expect(results).to include(wcs)
        expect(results).not_to include(waltz)
      end
    end

    context "with string inputs" do
      it "handles string tempo input" do
        results = described_class.new(tempo: "120", time_signature: "4").call
        expect(results).to include(cha_cha)
      end
    end
  end
end
