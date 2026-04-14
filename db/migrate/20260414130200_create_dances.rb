class CreateDances < ActiveRecord::Migration[8.1]
  def change
    create_table :dances do |t|
      t.string :name, null: false
      t.string :categories, array: true, default: []
      t.string :time_signature, null: false
      t.integer :time_signature_beats, null: false
      t.integer :min_tempo, null: false
      t.integer :max_tempo, null: false
      t.text :description

      t.timestamps
    end

    add_index :dances, :name, unique: true
    add_index :dances, :categories, using: :gin
  end
end
