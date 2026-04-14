FactoryBot.define do
  factory :dance do
    sequence(:name) { |n| "Dance #{n}" }
    categories { ["social"] }
    time_signature { "4/4" }
    time_signature_beats { 4 }
    min_tempo { 100 }
    max_tempo { 140 }
    description { "A test dance" }

    trait :waltz do
      name { "Waltz" }
      categories { ["smooth"] }
      time_signature { "3/4" }
      time_signature_beats { 3 }
      min_tempo { 84 }
      max_tempo { 96 }
    end

    trait :cha_cha do
      name { "Cha Cha" }
      categories { ["rhythm", "latin"] }
      time_signature { "4/4" }
      time_signature_beats { 4 }
      min_tempo { 112 }
      max_tempo { 128 }
    end

    trait :west_coast_swing do
      name { "West Coast Swing" }
      categories { ["swing", "social"] }
      time_signature { "4/4" }
      time_signature_beats { 4 }
      min_tempo { 80 }
      max_tempo { 130 }
    end

    trait :salsa do
      name { "Salsa" }
      categories { ["rhythm", "latin", "social"] }
      time_signature { "4/4" }
      time_signature_beats { 4 }
      min_tempo { 160 }
      max_tempo { 220 }
    end
  end
end
