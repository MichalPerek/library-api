class CreateBorrowings < ActiveRecord::Migration[8.1]
  def change
    create_table :borrowings do |t|
      t.references :book, null: false, foreign_key: { on_delete: :restrict }, index: false
      t.references :reader, null: false, foreign_key: { on_delete: :restrict }
      t.datetime :borrowed_at, null: false
      t.date :due_on, null: false
      t.datetime :returned_at
      t.datetime :due_soon_reminder_sent_at
      t.datetime :due_date_reminder_sent_at

      t.timestamps

      # The guarantee that a book cannot be on loan twice at the same time.
      t.index :book_id, unique: true, where: "returned_at IS NULL", name: "index_borrowings_one_active_per_book"
      t.index [ :book_id, :borrowed_at ]
      t.index :due_on, where: "returned_at IS NULL", name: "index_borrowings_active_by_due_on"
      t.check_constraint "returned_at IS NULL OR returned_at >= borrowed_at", name: "borrowings_returned_after_borrowed"
    end
  end
end
