class CreateSongDances < ActiveRecord::Migration[8.1]
  def change
    create_table :song_dances do |t|
      t.references :song, null: false, foreign_key: true
      t.references :dance, null: false, foreign_key: true
      t.string :match_type, null: false
      t.float :confidence
      t.text :reasoning

      t.timestamps
    end

    add_index :song_dances, [:song_id, :dance_id], unique: true
  end
end
