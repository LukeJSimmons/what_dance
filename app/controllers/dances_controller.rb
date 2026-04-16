class DancesController < ApplicationController
  def index
    @categories = Dance::CATEGORIES
    dances = Dance.left_joins(:songs)
                  .select("dances.*, COUNT(CASE WHEN songs.analyzed = true THEN 1 END) AS songs_count")
                  .group("dances.id")
                  .order(:name)
    @dances_by_category = @categories.index_with { |cat| dances.select { |d| d.categories.include?(cat) } }
  end

  def show
    @dance = Dance.find(params[:id])
    @songs = @dance.songs.where(analyzed: true).order(created_at: :desc)
    @recent_songs = @songs.limit(10)
    @total_songs = @songs.count
  end
end
