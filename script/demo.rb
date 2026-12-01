# Shows the reminders running on the real queue. Each run adds two loans, due
# today and in three days, has Sidekiq email them, then tries to send them again.
#
#   docker compose exec web bin/rails runner script/demo.rb

require "sidekiq/api"

abort "For development only: it adds data." unless Rails.env.development?

def wait_for(what, seconds: 30)
  deadline = Time.current + seconds
  until yield
    abort "Timed out waiting for #{what}. Are worker and mailer-worker running?" if Time.current > deadline

    sleep 0.5
  end
end

def unused_number(model, column)
  loop do
    number = format("%06d", SecureRandom.random_number(1_000_000))
    return number unless model.exists?(column => number)
  end
end

puts "Recurring jobs registered in Redis:"
%w[ send_due_reminders report_missed_reminders ].each do |name|
  job = Sidekiq::Cron::Job.find(name) or abort "  #{name} is missing. Is a worker running?"
  puts "  #{name}: #{job.cron} (#{job.status})"
end

card_number = unused_number(Reader, :card_number)
email = "demo-#{card_number}@example.com"
reader = Readers::Create.call(attributes: { card_number: card_number, name: "Demo Reader", email: email })

loans = { "due_soon" => Borrowing::DUE_SOON_DAYS, "due_today" => 0 }.to_h do |kind, days_left|
  serial_number = unused_number(Book, :serial_number)
  book = Books::Create.call(
    attributes: { serial_number: serial_number, title: "Demo #{kind.humanize.downcase}", author: "Demo" }
  )
  loan = Borrowings::Create.call(book: book, reader: reader)
  # A loan always starts now, so move this one into the past.
  borrowed_at = (Date.current + days_left - Borrowing::LOAN_PERIOD_DAYS).in_time_zone.change(hour: 12)
  loan.update!(borrowed_at: borrowed_at, due_on: Borrowing.due_date_for(borrowed_at))
  puts "Loan #{loan.id}: book #{serial_number}, due #{loan.due_on}"

  [ kind, loan ]
end

sent_times = lambda do
  loans.map { |kind, loan| loan.reload[Borrowing::REMINDER_COLUMNS.fetch(kind)[:sent]] }
end

puts "\nQueuing the scan..."
SendDueRemindersJob.perform_later
wait_for("both reminders") { sent_times.call.all? }
first_sent = sent_times.call
loans.keys.zip(first_sent) { |kind, time| puts "  #{kind} sent at #{time.iso8601}" }

puts "\nQueuing the scan again, plus each reminder directly..."
SendDueRemindersJob.perform_later
loans.each { |kind, loan| SendReminderJob.perform_later(loan.id, kind) }
wait_for("the queues to empty") { %w[ default mailers ].all? { |queue| Sidekiq::Queue.new(queue).size.zero? } }
sleep 2 # A job leaves its queue just before it runs.
abort "A reminder was sent twice." unless sent_times.call == first_sent
puts "  nothing was sent again"

puts <<~NEXT

  See the two emails (the count should be 2):
    docker compose logs mailer-worker | grep -c "To: #{email}"
    docker compose logs mailer-worker | grep -A8 "To: #{email}"
NEXT
