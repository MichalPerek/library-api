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

ActiveRecord::Schema[8.1].define(version: 2026_12_01_000002) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "books", force: :cascade do |t|
    t.string "serial_number", limit: 6, null: false
    t.string "title", null: false
    t.string "author", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["serial_number"], name: "index_books_on_serial_number", unique: true
    t.check_constraint "btrim(author::text) <> ''::text", name: "books_author_present"
    t.check_constraint "btrim(title::text) <> ''::text", name: "books_title_present"
    t.check_constraint "char_length(author::text) <= 255", name: "books_author_length"
    t.check_constraint "char_length(title::text) <= 500", name: "books_title_length"
    t.check_constraint "serial_number::text ~ '^[0-9]{6}$'::text", name: "books_serial_number_format"
  end

  create_table "borrowings", force: :cascade do |t|
    t.bigint "book_id", null: false
    t.bigint "reader_id", null: false
    t.datetime "borrowed_at", null: false
    t.date "due_on", null: false
    t.datetime "returned_at"
    t.datetime "due_soon_reminder_sent_at"
    t.datetime "due_date_reminder_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "due_soon_reminder_claimed_at"
    t.datetime "due_date_reminder_claimed_at"
    t.index ["book_id", "borrowed_at"], name: "index_borrowings_on_book_id_and_borrowed_at"
    t.index ["book_id"], name: "index_borrowings_one_active_per_book", unique: true, where: "(returned_at IS NULL)"
    t.index ["due_on"], name: "index_borrowings_active_by_due_on", where: "(returned_at IS NULL)"
    t.index ["reader_id"], name: "index_borrowings_on_reader_id"
    t.check_constraint "returned_at IS NULL OR returned_at >= borrowed_at", name: "borrowings_returned_after_borrowed"
  end

  create_table "readers", force: :cascade do |t|
    t.string "card_number", limit: 6, null: false
    t.string "name", null: false
    t.string "email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_readers_on_lower_email", unique: true
    t.index ["card_number"], name: "index_readers_on_card_number", unique: true
    t.check_constraint "btrim(name::text) <> ''::text", name: "readers_name_present"
    t.check_constraint "card_number::text ~ '^[0-9]{6}$'::text", name: "readers_card_number_format"
    t.check_constraint "char_length(email::text) <= 254", name: "readers_email_length"
    t.check_constraint "char_length(name::text) <= 255", name: "readers_name_length"
  end

  add_foreign_key "borrowings", "books", on_delete: :restrict
  add_foreign_key "borrowings", "readers", on_delete: :restrict
end
