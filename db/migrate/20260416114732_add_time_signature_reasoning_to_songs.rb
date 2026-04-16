class AddTimeSignatureReasoningToSongs < ActiveRecord::Migration[8.1]
  def change
    add_column :songs, :time_signature_reasoning, :text
  end
end
