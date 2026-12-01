require "rails_helper"

RSpec.describe ApplicationJob, type: :job do
  describe ".retry_delay" do
    it "doubles with every attempt, plus up to 20% jitter" do
      [ 15, 30, 60, 120, 240 ].each.with_index(1) do |base, attempt|
        expect(described_class.retry_delay(attempt)).to be_between(base, base * 1.2)
      end
    end

    it "finishes all retries before the next scan 15 minutes later" do
      longest = (1...described_class::MAX_ATTEMPTS).sum { |attempt| described_class.retry_delay(attempt) }

      expect(longest).to be < 15.minutes
    end
  end

  it "retries a failed scan" do
    allow(Borrowing).to receive(:awaiting_reminder).and_raise(ActiveRecord::ConnectionNotEstablished)

    SendDueRemindersJob.perform_now

    expect(SendDueRemindersJob).to have_been_enqueued
  end

  it "does not count waiting for a claimed reminder as a failed attempt" do
    borrowing = create(:borrowing, due_on: Date.current, due_date_reminder_claimed_at: Time.current)
    job = SendReminderJob.new(borrowing.id, "due_today")
    failures = { "[StandardError]" => described_class::MAX_ATTEMPTS - 1 }
    job.exception_executions = failures.dup

    job.perform_now

    expect(enqueued_jobs.sole["exception_executions"]).to eq(failures)
  end

  it "gives up after the last attempt and hands the error to Sidekiq" do
    job = SendReminderJob.new(0, "unknown_kind")
    job.exception_executions = { "[StandardError]" => described_class::MAX_ATTEMPTS - 1 }

    expect { job.perform_now }.to raise_error(KeyError)
    expect(SendReminderJob).not_to have_been_enqueued
  end
end
