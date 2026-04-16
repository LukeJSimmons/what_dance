FactoryBot.define do
  factory :song do
    sequence(:spotify_id) { |n| "spotify_track_#{n}" }
    title { "Test Song" }
    artist { "Test Artist" }
    album { "Test Album" }
    audio_features_source { "pending" }
    analyzed { false }

    trait :analyzed do
      analyzed { true }
      tempo { 120.0 }
      time_signature { 4 }
      energy { 0.7 }
      audio_features_source { "ai_estimated" }
      time_signature_source { "ai_initial" }
    end

    trait :ai_estimated do
      analyzed { true }
      tempo { 90.0 }
      time_signature { 3 }
      energy { 0.5 }
      audio_features_source { "ai_estimated" }
    end
  end
end
