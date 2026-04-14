class Dance < ApplicationRecord
  CATEGORIES = %w[smooth rhythm swing latin social].freeze

  validates :name, presence: true, uniqueness: true
  validates :time_signature, presence: true
  validates :time_signature_beats, presence: true, numericality: { greater_than: 0 }
  validates :min_tempo, presence: true, numericality: { greater_than: 0 }
  validates :max_tempo, presence: true, numericality: { greater_than: :min_tempo }

  has_many :song_dances, dependent: :destroy
  has_many :songs, through: :song_dances

  scope :in_category, ->(category) { where("? = ANY(categories)", category) }
  scope :matching_tempo_and_time_signature, ->(tempo, time_sig_beats) {
    where("min_tempo <= CAST(? AS numeric) AND max_tempo >= CAST(? AS numeric) AND time_signature_beats = ?", tempo, tempo, time_sig_beats)
  }
end
