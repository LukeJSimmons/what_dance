class DancesController < ApplicationController
  def index
    @categories = Dance::CATEGORIES
    @dances_by_category = {}
    @categories.each do |cat|
      @dances_by_category[cat] = Dance.in_category(cat).order(:name)
    end
  end

  def show
    @dance = Dance.find(params[:id])
    @recent_songs = @dance.songs.where(analyzed: true).order(created_at: :desc).limit(10)
  end
end
