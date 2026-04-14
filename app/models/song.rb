class Song < ApplicationRecord
  AUDIO_FEATURES_SOURCES = %w[pending spotify ai_estimated].freeze

  validates :spotify_id, presence: true, uniqueness: true
  validates :title, presence: true
  validates :artist, presence: true
  validates :audio_features_source, inclusion: { in: AUDIO_FEATURES_SOURCES }

  has_many :song_dances, dependent: :destroy
  has_many :dances, through: :song_dances
end
