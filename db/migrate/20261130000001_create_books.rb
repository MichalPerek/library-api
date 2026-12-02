class CreateBooks < ActiveRecord::Migration[8.1]
  def change
    create_table :books do |t|
      t.string :serial_number, limit: 6, null: false
      t.string :title, null: false
      t.string :author, null: false
      t.datetime :deleted_at

      t.timestamps

      t.index :serial_number, unique: true
      t.check_constraint "serial_number ~ '^[0-9]{6}$'", name: "books_serial_number_format"
      t.check_constraint "btrim(title) <> ''", name: "books_title_present"
      t.check_constraint "btrim(author) <> ''", name: "books_author_present"
    end
  end
end
