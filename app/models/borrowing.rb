class Borrowing < ApplicationRecord
  LOAN_PERIOD_DAYS = 30
  DUE_SOON_DAYS = 3

  # Each kind matches a ReminderMailer method. `claimed` marks that a worker is
  # sending that reminder right now, `sent` that it has gone out.
  REMINDER_COLUMNS = {
    "due_soon" => { claimed: :due_soon_reminder_claimed_at, sent: :due_soon_reminder_sent_at },
    "due_today" => { claimed: :due_date_reminder_claimed_at, sent: :due_date_reminder_sent_at }
  }.freeze

  # After this long a claim counts as abandoned. It must exceed the mail server
  # timeouts and be shorter than the gap between scheduled scans.
  REMINDER_CLAIM_TIMEOUT = 10.minutes

  belongs_to :book
  belongs_to :reader

  scope :active, -> { where(returned_at: nil) }

  # Active borrowings that should get this reminder now and have not had it yet.
  # "Due soon" covers a range of days, so a run missed because of downtime is
  # made up on a following day.
  scope :awaiting_reminder, ->(kind) {
    today = Date.current
    due_on = { "due_soon" => (today + 1)..(today + DUE_SOON_DAYS), "due_today" => today }.fetch(kind)

    active.where(due_on: due_on, REMINDER_COLUMNS.fetch(kind)[:sent] => nil)
  }

  # Takes the right to send one reminder. It is a single UPDATE, so of several
  # workers only one gets true, and no lock is held once it returns.
  def self.claim_reminder(id, kind)
    column = REMINDER_COLUMNS.fetch(kind)[:claimed]

    awaiting_reminder(kind)
      .where(id: id, column => [ nil, ..REMINDER_CLAIM_TIMEOUT.ago ])
      .update_all(column => Time.current) == 1
  end

  # The due date is a calendar day in the library's time zone. It is stored, so
  # a later change of the loan period does not move existing due dates.
  def self.due_date_for(borrowed_at)
    borrowed_at.in_time_zone.to_date + LOAN_PERIOD_DAYS
  end

  def overdue?
    returned_at.nil? && due_on < Date.current
  end
end
