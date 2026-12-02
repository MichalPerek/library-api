# Shows the reminders running on the real queue. Each run adds two loans and has
# Solid Queue (inside the web container's Puma) email their reminders, then
# tries to send them again.
#
# - Loan A is due in three days: its early reminder is sent.
# - Loan B is due today: its due date reminder was being sent by a worker that
#   died 11 minutes ago, so it is taken over. Its early reminder is too late and
#   is given up on.
#
#   docker compose exec web bin/rails runner script/demo.rb

abort "For development only: it adds data." unless Rails.env.development?

# `runner` caches queries, so a repeated read would never see another process's change.
def wait_for(what, seconds: 30)
  deadline = Time.current + seconds
  until ActiveRecord::Base.uncached { yield }
    abort "Timed out waiting for #{what}. Is web running the jobs (SOLID_QUEUE_IN_PUMA)?" if Time.current > deadline

    sleep 0.5
  end
end

# Waits until every job queued since `last_id`, and every job those queued, has finished.
def wait_for_jobs_after(last_id)
  jobs = SolidQueue::Job.where(id: (last_id + 1)..)
  wait_for("the queues to empty") { jobs.where(finished_at: nil).where.missing(:failed_execution).none? }
  failed = ActiveRecord::Base.uncached { jobs.joins(:failed_execution).pluck(:class_name) }
  abort "Jobs failed: #{failed.join(", ")}. See solid_queue_failed_executions." if failed.any?
end

def last_job_id
  ActiveRecord::Base.uncached { SolidQueue::Job.maximum(:id) } || 0
end

def unused_number(model, column)
  loop do
    number = format("%06d", SecureRandom.random_number(1_000_000))
    return number unless model.exists?(column => number)
  end
end

def state(loan)
  ActiveRecord::Base.uncached do
    loan.reminders.order(:kind).to_h { |r| [ r.kind, [ r.status, r.attempts, r.sent_at&.to_i ] ] }
  end
end

def show(loans)
  loans.each do |name, loan|
    states = state(loan).map { |kind, (status, attempts, _)| "#{kind} #{status} (attempts: #{attempts})" }
    puts "  #{name}: #{states.join(", ")}"
  end
end

puts "Recurring task registered by Solid Queue:"
task = SolidQueue::RecurringTask.find_by(key: "send_due_reminders") or abort "  send_due_reminders is missing. Is web running the jobs?"
last_run = task.last_enqueued_time&.in_time_zone&.strftime("%H:%M") || "not yet"
puts "  send_due_reminders: #{task.schedule}, #{task.class_name} on #{task.queue_name} (last run: #{last_run})"

card_number = unused_number(Reader, :card_number)
email = "demo-#{card_number}@example.com"
reader = ReadersService::Create.call(attributes: { card_number: card_number, name: "Demo Reader", email: email })

loans = { "A (due in 3 days)" => Reminder::DUE_SOON_DAYS, "B (due today)" => 0 }.to_h do |name, days_left|
  book = BooksService::Create.call(
    attributes: { serial_number: unused_number(Book, :serial_number), title: "Demo loan #{name[0]}", author: "Demo" }
  )
  loan = BorrowingsService::Create.call(book: book, reader: reader)

  # A loan always starts now, so move this one into the past and schedule its reminders again.
  Borrowing.transaction do
    borrowed_at = (Date.current + days_left - Borrowing::LOAN_PERIOD_DAYS).in_time_zone.change(hour: 12)
    loan.update!(borrowed_at: borrowed_at, due_on: Borrowing.due_date_for(borrowed_at))
    Reminder.where(borrowing_id: loan.id).delete_all
    RemindersService::Schedule.call(borrowing: loan)
    # Today's send time may still be ahead (it is spread over the night); the demo sends now.
    Reminder.where(borrowing_id: loan.id, scheduled_at: Time.current..Time.current.end_of_day).update_all(scheduled_at: Time.current)
  end
  puts "Loan #{name}: book #{book.serial_number}, due #{loan.due_on}"

  [ name, loan ]
end
loan_a, loan_b = loans.values
loan_b.reminders.find_by!(kind: "due_today").update!(status: "processing", claimed_at: 11.minutes.ago, attempts: 1)

puts "\nBefore the scan:"
show loans

puts "\nQueuing the scan..."
started_after = last_job_id
SendDueRemindersJob.perform_later
wait_for("the reminders") do
  state(loan_a)["due_soon"].first == "sent" && state(loan_b)["due_today"].first == "sent" &&
    state(loan_b)["due_soon"].first == "failed"
end
wait_for_jobs_after(started_after)
puts "After the scan:"
show loans
puts "  B's early reminder: #{loan_b.reminders.find_by!(kind: "due_soon").last_error}"
settled = loans.values.to_h { |loan| [ loan.id, state(loan) ] }

puts "\nQueuing the scan again, plus every reminder directly..."
started_after = last_job_id
SendDueRemindersJob.perform_later
loans.each_value { |loan| loan.reminders.each { |reminder| SendReminderJob.perform_later(reminder.id) } }
wait_for_jobs_after(started_after)
abort "A reminder was changed or sent again." unless loans.values.to_h { |loan| [ loan.id, state(loan) ] } == settled
puts "  nothing was sent again"

puts <<~NEXT

  See the emails (the count should be 2: one for A, one for B):
    docker compose logs web | grep -c "To: #{email}"
    docker compose logs web | grep -A8 "To: #{email}"
  See B's early reminder being given up on:
    docker compose logs web | grep "gave up" | tail -1
NEXT
