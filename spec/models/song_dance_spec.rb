require "rails_helper"

RSpec.describe SongDance, type: :model do
  describe "validations" do
    subject { build(:song_dance) }

    it { is_expected.to validate_presence_of(:match_type) }

    it "validates inclusion of match_type" do
      song_dance = build(:song_dance, match_type: "invalid_type")
      expect(song_dance).not_to be_valid
      expect(song_dance.errors[:match_type]).to be_present
    end

    it "is valid with match_type 'tempo_match'" do
      expect(build(:song_dance, match_type: "tempo_match")).to be_valid
    end

    it "is valid with match_type 'ai_recommended'" do
      expect(build(:song_dance, match_type: "ai_recommended")).to be_valid
    end

    it "is valid with match_type 'both'" do
      expect(build(:song_dance, match_type: "both")).to be_valid
    end

    it "is valid with match_type 'double_time'" do
      expect(build(:song_dance, match_type: "double_time")).to be_valid
    end

    it "validates uniqueness of dance_id scoped to song_id" do
      song = create(:song)
      dance = create(:dance)
      create(:song_dance, song: song, dance: dance)

      duplicate = build(:song_dance, song: song, dance: dance)
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:dance_id]).to be_present
    end

    it "allows same dance to be associated with different songs" do
      dance = create(:dance)
      song1 = create(:song)
      song2 = create(:song)

      create(:song_dance, song: song1, dance: dance)
      expect(build(:song_dance, song: song2, dance: dance)).to be_valid
    end

    it "allows same song to be associated with different dances" do
      song = create(:song)
      dance1 = create(:dance)
      dance2 = create(:dance)

      create(:song_dance, song: song, dance: dance1)
      expect(build(:song_dance, song: song, dance: dance2)).to be_valid
    end
  end

  describe "associations" do
    it { is_expected.to belong_to(:song) }
    it { is_expected.to belong_to(:dance) }
  end
end
