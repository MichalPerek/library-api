class CreateReaders < ActiveRecord::Migration[8.1]
  def change
    create_table :readers do |t|
      t.string :card_number, limit: 6, null: false
      t.string :name, null: false
      t.string :email, null: false

      t.timestamps

      t.index :card_number, unique: true
      t.index "lower(email)", unique: true, name: "index_readers_on_lower_email"
      t.check_constraint "card_number ~ '^[0-9]{6}$'", name: "readers_card_number_format"
      t.check_constraint "btrim(name) <> ''", name: "readers_name_present"
    end
  end
end
