# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_04_16_114732) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "dances", force: :cascade do |t|
    t.string "categories", default: [], array: true
    t.datetime "created_at", null: false
    t.text "description"
    t.integer "max_tempo", null: false
    t.integer "min_tempo", null: false
    t.string "name", null: false
    t.string "time_signature", null: false
    t.integer "time_signature_beats", null: false
    t.datetime "updated_at", null: false
    t.index ["categories"], name: "index_dances_on_categories", using: :gin
    t.index ["name"], name: "index_dances_on_name", unique: true
  end

  create_table "song_dances", force: :cascade do |t|
    t.float "confidence"
    t.datetime "created_at", null: false
    t.bigint "dance_id", null: false
    t.string "match_type", null: false
    t.text "reasoning"
    t.bigint "song_id", null: false
    t.datetime "updated_at", null: false
    t.index ["dance_id"], name: "index_song_dances_on_dance_id"
    t.index ["song_id", "dance_id"], name: "index_song_dances_on_song_id_and_dance_id", unique: true
    t.index ["song_id"], name: "index_song_dances_on_song_id"
  end

  create_table "songs", force: :cascade do |t|
    t.string "album"
    t.string "album_art_url"
    t.boolean "analyzed", default: false
    t.datetime "analyzed_at"
    t.string "artist", null: false
    t.string "audio_features_source", default: "pending"
    t.datetime "created_at", null: false
    t.float "energy"
    t.string "genre"
    t.string "spotify_id", null: false
    t.string "spotify_url"
    t.float "tempo"
    t.integer "time_signature"
    t.text "time_signature_reasoning"
    t.string "time_signature_source", default: "ai_initial"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.index ["analyzed"], name: "index_songs_on_analyzed"
    t.index ["spotify_id"], name: "index_songs_on_spotify_id", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  add_foreign_key "song_dances", "dances"
  add_foreign_key "song_dances", "songs"
end
