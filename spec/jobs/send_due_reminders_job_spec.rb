require "rails_helper"

RSpec.describe SendDueRemindersJob, type: :job do
  include ActiveJob::TestHelper

  # Borrowed on 1 November, so due on 1 December.
  let!(:borrowing) { create(:borrowing, borrowed_at: Time.zone.local(2026, 11, 1, 12)) }
  let(:morning) { Time.zone.local(2026, 11, 28, 9) }

  before do
    RemindersService::Schedule.call(borrowing: borrowing)
    allow(Rails.logger).to receive(:error)
  end

  def reminder(kind)
    borrowing.reminders.find_by!(kind: kind)
  end

  def queued_reminder_ids
    enqueued_jobs.select { |job| job["job_class"] == "SendReminderJob" }.flat_map { |job| job["arguments"] }
  end

  # One scan, and the sending of whatever it queued.
  def scan_and_send(at)
    travel_to(at) { perform_enqueued_jobs { described_class.perform_now } }
  end

  def subjects
    ActionMailer::Base.deliveries.map(&:subject)
  end

  describe "what it queues" do
    # Which reminders count as due is the scope's job, and is tested on the model.
    it "queues each reminder whose time has come" do
      travel_to(morning) { described_class.perform_now }

      expect(queued_reminder_ids).to eq([ reminder("due_soon").id ])
    end

    it "queues every due reminder once, however many batches it takes" do
      stub_const("#{described_class}::BATCH_SIZE", 2)
      due = create_list(:reminder, 4, scheduled_at: morning - 1.day).map(&:id) << reminder("due_soon").id

      travel_to(morning) { described_class.perform_now }

      expect(queued_reminder_ids).to match_array(due)
    end
  end

  describe "over the days of a loan" do
    it "reminds three days before and again on the due date" do
      scan_and_send Time.zone.local(2026, 11, 28, 9)
      expect(subjects).to contain_exactly(a_string_including("is due on"))

      scan_and_send Time.zone.local(2026, 12, 1, 9)
      expect(subjects.size).to eq(2)
      expect(subjects.last).to include("due today")
      expect(borrowing.reminders.pluck(:status)).to all(eq("sent"))
    end

    it "does not send the same reminder twice, however often it scans" do
      scan_and_send morning
      scan_and_send morning + 15.minutes
      scan_and_send morning + 1.day

      expect(subjects.size).to eq(1)
      expect(reminder("due_soon").attempts).to eq(1)
    end

    it "sends only the due date reminder when downtime covered the early one's whole window" do
      scan_and_send Time.zone.local(2026, 12, 1, 9)

      expect(subjects).to contain_exactly(a_string_including("due today"))
      expect(reminder("due_soon").status).to eq("failed")
      expect(reminder("due_today").status).to eq("sent")
    end

    it "sends nothing for a book returned early, or returned after the job was queued" do
      travel_to(morning) do
        described_class.perform_now
        BorrowingsService::Return.call(book: borrowing.book, borrowing_id: borrowing.id)
        perform_enqueued_jobs
      end
      scan_and_send Time.zone.local(2026, 12, 1, 9)

      expect(subjects).to be_empty
      expect(borrowing.reminders.pluck(:status)).to all(eq("cancelled"))
    end
  end

  describe "after trouble" do
    it "finds everything again after the queue was lost" do
      travel_to(morning) { described_class.perform_now }
      expect(queued_reminder_ids).not_to be_empty
      clear_enqueued_jobs # the queued jobs were lost

      scan_and_send morning + 15.minutes

      expect(subjects.size).to eq(1)
      expect(reminder("due_soon").status).to eq("sent")
    end

    it "finds a reminder again whose worker died with the queue" do
      reminder("due_soon").update!(status: "processing", claimed_at: morning, attempts: 1)

      scan_and_send morning + 9.minutes # the claim is still valid
      expect(subjects).to be_empty

      scan_and_send morning + 15.minutes
      expect(subjects.size).to eq(1)
      expect(reminder("due_soon").attempts).to eq(2)
    end

    it "does not restart the attempts of a reminder that has used them all" do
      reminder("due_today").delete
      FlakyMailServer.down

      # Scans every 30 minutes, day and night, for three days.
      (0..(3 * 24 * 2)).each { |step| scan_and_send morning + (step * 30).minutes }

      expect(reminder("due_soon")).to have_attributes(status: "failed", attempts: Reminder::MAX_ATTEMPTS)
    end
  end
end
