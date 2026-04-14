require "rails_helper"

# End-to-end integration test for the song analysis pipeline.
#
# Uses VCR cassettes so no live API calls are made during test runs.
# To re-record cassettes with fresh real responses, delete the cassette file and run:
#   bundle exec rspec spec/integration/song_analysis_e2e_spec.rb
#
# Run normally (replay from cassette):
#   bundle exec rspec spec/integration/song_analysis_e2e_spec.rb
RSpec.describe "Song analysis end-to-end", type: :integration do
  before(:all) do
    dance_attrs = [
      { name: "Waltz",            categories: ["smooth"],                    time_signature: "3/4", time_signature_beats: 3, min_tempo: 84,  max_tempo: 96  },
      { name: "Viennese Waltz",   categories: ["smooth"],                    time_signature: "3/4", time_signature_beats: 3, min_tempo: 150, max_tempo: 180 },
      { name: "Tango",            categories: ["smooth"],                    time_signature: "4/4", time_signature_beats: 4, min_tempo: 120, max_tempo: 132 },
      { name: "Foxtrot",          categories: ["smooth"],                    time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 136 },
      { name: "Quickstep",        categories: ["smooth"],                    time_signature: "4/4", time_signature_beats: 4, min_tempo: 192, max_tempo: 208 },
      { name: "Cha Cha",          categories: ["rhythm", "latin"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 128 },
      { name: "Rumba",            categories: ["rhythm", "latin"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 96,  max_tempo: 144 },
      { name: "Samba",            categories: ["latin"],                     time_signature: "2/4", time_signature_beats: 2, min_tempo: 96,  max_tempo: 104 },
      { name: "Paso Doble",       categories: ["latin"],                     time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 124 },
      { name: "Jive",             categories: ["latin", "swing"],            time_signature: "4/4", time_signature_beats: 4, min_tempo: 152, max_tempo: 176 },
      { name: "East Coast Swing", categories: ["rhythm", "swing"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 136, max_tempo: 144 },
      { name: "West Coast Swing", categories: ["swing", "social"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 80,  max_tempo: 130 },
      { name: "Lindy Hop",        categories: ["swing", "social"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 120, max_tempo: 180 },
      { name: "Salsa",            categories: ["rhythm", "latin", "social"], time_signature: "4/4", time_signature_beats: 4, min_tempo: 160, max_tempo: 220 },
      { name: "Bachata",          categories: ["latin", "social"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 108, max_tempo: 152 },
      { name: "Argentine Tango",  categories: ["social"],                    time_signature: "4/4", time_signature_beats: 4, min_tempo: 112, max_tempo: 140 },
      { name: "Bolero",           categories: ["rhythm"],                    time_signature: "4/4", time_signature_beats: 4, min_tempo: 96,  max_tempo: 104 },
      { name: "Mambo",            categories: ["rhythm", "latin"],           time_signature: "4/4", time_signature_beats: 4, min_tempo: 180, max_tempo: 200 },
      { name: "Blues",            categories: ["social"],                    time_signature: "4/4", time_signature_beats: 4, min_tempo: 40,  max_tempo: 100 }
    ]
    dance_attrs.each do |attrs|
      Dance.find_or_create_by!(name: attrs[:name]) { |d| d.assign_attributes(attrs.except(:name)) }
    end
  end

  after(:all) do
    SongDance.delete_all
    Song.delete_all
    Dance.delete_all
  end

  # "Stayin' Alive" by Bee Gees — ~103 BPM, 4/4, high-energy disco.
  # Spotify audio features are 403 (deprecated for new apps), so the AI estimation path is exercised.
  # Expected dances at ~103 BPM 4/4: Rumba (96–144) and/or West Coast Swing (80–130).
  describe "Stayin' Alive by Bee Gees", vcr: { cassette_name: "song_analysis/stayin_alive", record: :new_episodes } do
    let(:song) do
      Song.create!(
        spotify_id: "3MrRksHupTVEQ7YbA0FsZK",
        title: "Stayin' Alive",
        artist: "Bee Gees",
        album: "Saturday Night Fever"
      )
    end

    subject(:result) { SongAnalysisOrchestrator.new(song: song).call }

    it "marks the song as analyzed" do
      expect(result.analyzed?).to be true
    end

    it "populates audio features via AI estimation (Spotify audio features are deprecated)" do
      expect(result.tempo).to be_present
      expect(result.tempo).to be > 0
      expect(result.time_signature).to be_present
      expect(result.energy).to be_present
    end

    it "records audio_features_source as ai_estimated" do
      expect(result.audio_features_source).to eq("ai_estimated")
    end

    it "creates at least one dance recommendation" do
      result
      expect(song.song_dances.count).to be >= 1
    end

    it "produces recommendations with valid structure" do
      result
      song.song_dances.each do |sd|
        expect(sd.dance).to be_present
        expect(sd.confidence).to be_between(0.0, 1.0)
        expect(sd.match_type).to be_in(%w[tempo_match ai_recommended both])
        expect(sd.reasoning).to be_present
      end
    end

    it "includes a dance appropriate for ~103 BPM 4/4 disco (Rumba or West Coast Swing)" do
      result
      dance_names = song.song_dances.map { |sd| sd.dance.name }
      expect(dance_names).to include("Rumba").or include("West Coast Swing")
    end
  end
end
