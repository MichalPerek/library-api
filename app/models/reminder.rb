class Reminder < ApplicationRecord
  DUE_SOON_DAYS = 3
  MAX_ATTEMPTS = 6

  # A claim is a worker's right to send. Must exceed mail server timeouts.
  CLAIM_TIMEOUT = 10.minutes

  # A reminder goes out at a random moment this long after its day starts, so a
  # day when many books are due spreads its email over the night instead of one
  # burst at midnight, and every reader still has it by morning.
  SEND_SPREAD = 5.hours

  # The wait before the next attempt, which doubles after each failure. The
  # retry then goes with the first scan after it (they run every 30 minutes).
  FIRST_RETRY_DELAY = 15.minutes

  # Up to this share of the wait is added at random, so the reminders that
  # failed together (a mail server outage) do not all come back together.
  RETRY_JITTER = 0.2

  LAST_ERROR_LIMIT = 1_000

  # Each kind is sent from `from` days after the due date, and stops being worth
  # sending at `until` days after it. Later than that it would be wrong ("due in
  # three days" on the due date), so it is given up instead. A new kind, such as
  # an overdue notice, is one more entry here, an enum value and a mailer method.
  SCHEDULE = {
    "due_soon" => { from: -DUE_SOON_DAYS, until: 0 },
    "due_today" => { from: 0, until: 1 }
  }.freeze

  belongs_to :borrowing

  enum :kind, SCHEDULE.keys.index_with(&:itself), validate: true
  enum :status, %w[ pending processing sent cancelled failed ].index_with(&:itself), default: "pending", validate: true

  validates :kind, uniqueness: { scope: :borrowing_id }
  validates :scheduled_at, presence: true
  validates :attempts, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  # Not finished: still to be sent, or being sent by a worker.
  scope :outstanding, -> { where(status: %w[ pending processing ]) }

  # Ready for a worker: its time has come, or its worker has gone quiet.
  scope :due, ->(now = Time.current) {
    where(status: "pending", scheduled_at: ..now)
      .or(where(status: "processing", claimed_at: ..(now - CLAIM_TIMEOUT)))
  }

  # `spread` goes from 0 (local midnight) to 1 (SEND_SPREAD later).
  def self.first_send_at(due_on, kind, spread: rand)
    (due_on + SCHEDULE.fetch(kind).fetch(:from)).in_time_zone + (SEND_SPREAD * spread).to_i.seconds
  end

  # In whole seconds. `jitter` goes from 0 (no extra wait) to 1 (the most).
  def self.retry_delay(attempts, jitter: rand)
    (FIRST_RETRY_DELAY * 2**(attempts - 1) * (1 + RETRY_JITTER * jitter)).to_i.seconds
  end

  def window_ends_at
    (borrowing.due_on + SCHEDULE.fetch(kind).fetch(:until)).in_time_zone
  end
end
