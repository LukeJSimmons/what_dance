class AddAnalyzedAtToSongs < ActiveRecord::Migration[8.1]
  def change
    add_column :songs, :analyzed_at, :datetime
  end
end
