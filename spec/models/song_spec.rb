require "rails_helper"

RSpec.describe Song, type: :model do
  describe "validations" do
    subject { build(:song) }

    it { is_expected.to validate_presence_of(:spotify_id) }
    it { is_expected.to validate_uniqueness_of(:spotify_id) }
    it { is_expected.to validate_presence_of(:title) }
    it { is_expected.to validate_presence_of(:artist) }

    it "validates inclusion of audio_features_source" do
      song = build(:song, audio_features_source: "invalid_source")
      expect(song).not_to be_valid
      expect(song.errors[:audio_features_source]).to be_present
    end

    it "is valid with audio_features_source of 'pending'" do
      expect(build(:song, audio_features_source: "pending")).to be_valid
    end

    it "is valid with audio_features_source of 'ai_estimated'" do
      expect(build(:song, audio_features_source: "ai_estimated")).to be_valid
    end

    it "is not valid with audio_features_source of 'spotify'" do
      expect(build(:song, audio_features_source: "spotify")).not_to be_valid
    end

    it "is valid with time_signature_source of 'ai_initial'" do
      expect(build(:song, time_signature_source: "ai_initial")).to be_valid
    end

    it "is valid with time_signature_source of 'ai_gate_corrected'" do
      expect(build(:song, time_signature_source: "ai_gate_corrected")).to be_valid
    end

    it "is valid with time_signature_source of 'user_corrected'" do
      expect(build(:song, time_signature_source: "user_corrected")).to be_valid
    end

    it "is valid with nil time_signature_source" do
      expect(build(:song, time_signature_source: nil)).to be_valid
    end

    it "is not valid with an unrecognised time_signature_source" do
      expect(build(:song, time_signature_source: "spotify")).not_to be_valid
    end
  end

  describe "associations" do
    it { is_expected.to have_many(:song_dances).dependent(:destroy) }
    it { is_expected.to have_many(:dances).through(:song_dances) }
  end

  describe "analyzed trait" do
    it "creates an analyzed song with AI-estimated features" do
      song = create(:song, :analyzed)
      expect(song.analyzed).to be true
      expect(song.tempo).to eq(120.0)
      expect(song.time_signature).to eq(4)
      expect(song.audio_features_source).to eq("ai_estimated")
      expect(song.time_signature_source).to eq("ai_initial")
    end
  end

  describe "ai_estimated trait" do
    it "creates an analyzed song with AI-estimated features" do
      song = create(:song, :ai_estimated)
      expect(song.analyzed).to be true
      expect(song.tempo).to eq(90.0)
      expect(song.time_signature).to eq(3)
      expect(song.audio_features_source).to eq("ai_estimated")
    end
  end
end
