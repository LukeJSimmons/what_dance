class DanceMatcherService
  def initialize(tempo:, time_signature:)
    @tempo = tempo.to_f
    @time_signature = time_signature.to_i
  end

  def call
    return Dance.none if @tempo.zero? || @time_signature.zero?

    Dance.matching_tempo_and_time_signature(@tempo, @time_signature)
  end
end
