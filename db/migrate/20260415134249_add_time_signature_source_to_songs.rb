class AddTimeSignatureSourceToSongs < ActiveRecord::Migration[8.1]
  def change
    add_column :songs, :time_signature_source, :string, default: "ai_initial"
  end
end
