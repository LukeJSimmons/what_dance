FactoryBot.define do
  factory :song_dance do
    song
    dance
    match_type { "both" }
    confidence { 0.8 }
    reasoning { "Good tempo and style match" }
  end
end
