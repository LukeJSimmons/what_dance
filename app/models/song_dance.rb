class SongDance < ApplicationRecord
  MATCH_TYPES = %w[tempo_match ai_recommended both double_time].freeze

  belongs_to :song
  belongs_to :dance

  validates :match_type, presence: true, inclusion: { in: MATCH_TYPES }
  validates :dance_id, uniqueness: { scope: :song_id }
end
