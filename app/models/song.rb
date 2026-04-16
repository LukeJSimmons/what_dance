class Song < ApplicationRecord
  AUDIO_FEATURES_SOURCES = %w[pending ai_estimated].freeze
  TIME_SIGNATURE_SOURCES = %w[ai_initial ai_gate_corrected user_corrected].freeze

  validates :spotify_id, presence: true, uniqueness: true
  validates :title, presence: true
  validates :artist, presence: true
  validates :audio_features_source, inclusion: { in: AUDIO_FEATURES_SOURCES }
  validates :time_signature_source, inclusion: { in: TIME_SIGNATURE_SOURCES }, allow_nil: true

  has_many :song_dances, dependent: :destroy
  has_many :dances, through: :song_dances
end
