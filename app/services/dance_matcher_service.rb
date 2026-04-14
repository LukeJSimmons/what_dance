class DanceMatcherService
  def initialize(tempo:, time_signature:)
    @tempo = tempo.to_f
    @time_signature = time_signature.to_i
  end

  def call
    return Dance.none if @tempo.zero? || @time_signature.zero?

    Dance.matching_tempo_and_time_signature(@tempo, @time_signature)
  end

  def double_time_matches
    return Dance.none if @tempo.zero? || @time_signature.zero?

    doubled = @tempo * 2
    Dance.matching_tempo_and_time_signature(doubled, @time_signature)
         .where.not(id: call)
  end
end
