class Borrowing < ApplicationRecord
  LOAN_PERIOD_DAYS = 30
  DUE_SOON_DAYS = 3

  # Each kind matches a ReminderMailer method; the column records that it was sent.
  REMINDER_SENT_COLUMNS = {
    "due_soon" => :due_soon_reminder_sent_at,
    "due_today" => :due_date_reminder_sent_at
  }.freeze

  belongs_to :book
  belongs_to :reader

  scope :active, -> { where(returned_at: nil) }

  # Active borrowings that should get this reminder now and have not had it yet.
  # "Due soon" covers a range of days, so a run missed because of downtime is
  # made up on a following day.
  scope :awaiting_reminder, ->(kind) {
    today = Date.current
    due_on = { "due_soon" => (today + 1)..(today + DUE_SOON_DAYS), "due_today" => today }.fetch(kind)

    active.where(due_on: due_on, REMINDER_SENT_COLUMNS.fetch(kind) => nil)
  }

  # The due date is a calendar day in the library's time zone. It is stored, so
  # a later change of the loan period does not move existing due dates.
  def self.due_date_for(borrowed_at)
    borrowed_at.in_time_zone.to_date + LOAN_PERIOD_DAYS
  end

  def overdue?
    returned_at.nil? && due_on < Date.current
  end
end
