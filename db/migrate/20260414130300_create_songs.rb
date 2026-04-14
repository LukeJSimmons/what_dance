class CreateSongs < ActiveRecord::Migration[8.1]
  def change
    create_table :songs do |t|
      t.string :spotify_id, null: false
      t.string :title, null: false
      t.string :artist, null: false
      t.string :album
      t.string :album_art_url
      t.string :spotify_url
      t.float :tempo
      t.integer :time_signature
      t.float :energy
      t.string :genre
      t.string :audio_features_source, default: "pending"
      t.boolean :analyzed, default: false

      t.timestamps
    end

    add_index :songs, :spotify_id, unique: true
    add_index :songs, :analyzed
  end
end
