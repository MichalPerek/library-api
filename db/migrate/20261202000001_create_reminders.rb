class CreateReminders < ActiveRecord::Migration[8.1]
  # Written in SQL so that the migration does not depend on application code.
  KINDS = {
    # kind => [ days from the due date to the first send, sent column, claimed column ]
    "due_soon" => [ -3, :due_soon_reminder_sent_at, :due_soon_reminder_claimed_at ],
    "due_today" => [ 0, :due_date_reminder_sent_at, :due_date_reminder_claimed_at ]
  }.freeze

  def up
    create_table :reminders do |t|
      t.references :borrowing, null: false, foreign_key: { on_delete: :restrict }, index: false
      t.string :kind, null: false
      t.string :status, null: false, default: "pending"
      t.datetime :scheduled_at, null: false
      t.datetime :claimed_at
      t.datetime :sent_at
      t.integer :attempts, null: false, default: 0
      t.text :last_error
      t.timestamps

      t.index %i[ borrowing_id kind ], unique: true
      # What the scanner reads: reminders still to be sent, or being sent.
      t.index :scheduled_at, where: "status IN ('pending', 'processing')", name: "index_reminders_outstanding_by_scheduled_at"
      t.check_constraint "kind IN ('due_soon', 'due_today')", name: "reminders_kind_valid"
      t.check_constraint "status IN ('pending', 'processing', 'sent', 'cancelled', 'failed')", name: "reminders_status_valid"
      t.check_constraint "attempts >= 0", name: "reminders_attempts_not_negative"
      t.check_constraint "status <> 'processing' OR claimed_at IS NOT NULL", name: "reminders_processing_has_claim"
      t.check_constraint "(status = 'sent') = (sent_at IS NOT NULL)", name: "reminders_sent_has_sent_at"
      t.check_constraint "char_length(last_error) <= 1000", name: "reminders_last_error_length"
    end

    KINDS.each do |kind, (days, sent, claimed)|
      execute <<~SQL
        INSERT INTO reminders (borrowing_id, kind, status, scheduled_at, claimed_at, sent_at, attempts, created_at, updated_at)
        SELECT id, '#{kind}',
          CASE WHEN #{sent} IS NOT NULL THEN 'sent'
               WHEN returned_at IS NOT NULL THEN 'cancelled'
               WHEN #{claimed} IS NOT NULL THEN 'processing'
               ELSE 'pending' END,
          ((due_on + #{days})::timestamp AT TIME ZONE 'Europe/Warsaw') AT TIME ZONE 'UTC',
          #{claimed},
          #{sent},
          CASE WHEN #{claimed} IS NOT NULL OR #{sent} IS NOT NULL THEN 1 ELSE 0 END,
          now() AT TIME ZONE 'UTC', now() AT TIME ZONE 'UTC'
        FROM borrowings
      SQL
    end

    KINDS.each_value do |_, sent, claimed|
      remove_column :borrowings, sent
      remove_column :borrowings, claimed
    end
  end

  def down
    KINDS.each_value do |_, sent, claimed|
      add_column :borrowings, sent, :datetime
      add_column :borrowings, claimed, :datetime
    end

    KINDS.each do |kind, (_, sent, claimed)|
      execute <<~SQL
        UPDATE borrowings SET
          #{sent} = reminders.sent_at,
          #{claimed} = CASE WHEN reminders.status = 'processing' THEN reminders.claimed_at END
        FROM reminders
        WHERE reminders.borrowing_id = borrowings.id AND reminders.kind = '#{kind}'
      SQL
    end

    drop_table :reminders
  end
end
