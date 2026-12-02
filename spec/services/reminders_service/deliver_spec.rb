require "rails_helper"

RSpec.describe RemindersService::Deliver do
  # Borrowed on 1 November, so due on 1 December.
  let!(:borrowing) { create(:borrowing, borrowed_at: Time.zone.local(2026, 11, 1, 12)) }
  let!(:reminder) { create(:reminder, borrowing: borrowing, kind: "due_soon", scheduled_at: Time.zone.local(2026, 11, 28)) }
  let(:morning) { Time.zone.local(2026, 11, 28, 9) }

  def deliver(at: morning)
    travel_to(at) { described_class.call(reminder_id: reminder.id) }
  end

  def subjects
    ActionMailer::Base.deliveries.map(&:subject)
  end

  before { allow(Rails.logger).to receive(:error) }

  describe "sending" do
    it "emails the reader and records it" do
      deliver

      expect(ActionMailer::Base.deliveries.sole).to have_attributes(to: [ borrowing.reader.email ], subject: a_string_including("is due on"))
      expect(reminder.reload).to have_attributes(status: "sent", sent_at: morning, attempts: 1, last_error: nil)
    end
  end

  describe "reminders it leaves alone" do
    it "does nothing before the reminder's time" do
      deliver(at: Time.zone.local(2026, 11, 27, 23, 59))

      expect(subjects).to be_empty
      expect(reminder.reload).to have_attributes(status: "pending", attempts: 0)
    end

    it "does nothing for a reminder that is sent, cancelled or failed, or that does not exist" do
      %w[ sent cancelled failed ].each do |status|
        reminder.update!(status: status, sent_at: (morning if status == "sent"))

        deliver

        expect(reminder.reload).to have_attributes(status: status, attempts: 0)
      end
      expect { described_class.call(reminder_id: 0) }.not_to raise_error
      expect(subjects).to be_empty
    end

    it "does nothing while another worker holds the reminder" do
      claimed_at = morning - 1.minute
      reminder.update!(status: "processing", claimed_at: claimed_at, attempts: 1)

      deliver

      expect(subjects).to be_empty
      expect(reminder.reload).to have_attributes(status: "processing", claimed_at: claimed_at, attempts: 1)
    end

    it "cancels instead of sending when the book has been returned" do
      # Written directly: a return normally cancels the reminders itself.
      borrowing.update!(returned_at: morning - 1.hour)

      deliver

      expect(subjects).to be_empty
      expect(reminder.reload.status).to eq("cancelled")
    end
  end

  # The early reminder is useful until the due date arrives, the due date one until it ends.
  {
    "due_soon" => { last_good: Time.zone.local(2026, 11, 30, 23, 59), too_late: Time.zone.local(2026, 12, 1) },
    "due_today" => { last_good: Time.zone.local(2026, 12, 1, 23, 59), too_late: Time.zone.local(2026, 12, 2) }
  }.each do |kind, times|
    describe "a #{kind} reminder" do
      before { reminder.update!(kind: kind) }

      it "is still sent late in its window" do
        deliver(at: times[:last_good])

        expect(subjects.size).to eq(1)
      end

      it "is given up on, and logged, once the window has passed" do
        deliver(at: times[:too_late])

        expect(subjects).to be_empty
        expect(reminder.reload).to have_attributes(status: "failed", last_error: a_string_including("Too late"))
        expect(Rails.logger).to have_received(:error)
          .with(a_string_including("gave up", "reminder_id=#{reminder.id}", "kind=#{kind}", "due_on=2026-12-01"))
      end
    end
  end

  describe "when the mail server fails" do
    it "keeps the reminder for a later attempt, with the reason" do
      FlakyMailServer.down

      deliver

      expect(subjects).to be_empty
      expect(reminder.reload).to have_attributes(
        status: "pending", attempts: 1, scheduled_at: be_between(morning + 15.minutes, morning + 18.minutes), sent_at: nil,
        last_error: "IOError: connection reset"
      )
    end

    it "waits twice as long after each failure, then gives up for good" do
      FlakyMailServer.down
      gaps = []
      at = morning

      Reminder::MAX_ATTEMPTS.times do
        deliver(at: at)
        break if reminder.reload.failed?

        gaps << reminder.scheduled_at - at
        at = reminder.scheduled_at
      end
      deliver(at: morning + 2.days)

      expect(gaps).to match([ 15, 30, 60, 120, 240 ].map { |minutes| be_between(minutes * 60, minutes * 60 * 1.2) })
      expect(reminder.reload).to have_attributes(status: "failed", attempts: Reminder::MAX_ATTEMPTS)
      expect(Rails.logger).to have_received(:error).once.with(a_string_including("gave up", "IOError"))
    end

    it "sends it later when the failure was temporary" do
      FlakyMailServer.down
      deliver
      FlakyMailServer.up

      deliver(at: reminder.reload.scheduled_at)

      expect(subjects.size).to eq(1)
      expect(reminder.reload).to have_attributes(status: "sent", attempts: 2, last_error: nil)
    end

    it "keeps only the start of a very long error" do
      FlakyMailServer.down(IOError.new("x" * 5_000))

      deliver

      expect(reminder.reload.last_error.length).to eq(Reminder::LAST_ERROR_LIMIT)
    end
  end

  describe "when a worker stops" do
    it "leaves the reminder claimed, and the next worker takes it after the claim expires" do
      FlakyMailServer.down(Interrupt)

      expect { deliver }.to raise_error(Interrupt)
      expect(reminder.reload).to have_attributes(status: "processing", attempts: 1)

      FlakyMailServer.up
      deliver(at: morning + 1.minute)
      expect(subjects).to be_empty

      deliver(at: morning + Reminder::CLAIM_TIMEOUT + 1.minute)
      expect(reminder.reload).to have_attributes(status: "sent", attempts: 2)
    end

    it "gives up, without sending, when every attempt was a worker that stopped" do
      reminder.update!(status: "processing", claimed_at: morning - 1.hour, attempts: Reminder::MAX_ATTEMPTS)

      deliver

      expect(subjects).to be_empty
      expect(reminder.reload).to have_attributes(status: "failed", last_error: a_string_including("Workers stopped"))
    end
  end

  describe "a worker that lost its claim while sending" do
    %w[ succeeds fails ].each do |outcome|
      it "does not overwrite the newer claim when its send #{outcome}" do
        newer = morning + 11.minutes
        FlakyMailServer.on_send do
          reminder.update!(status: "processing", claimed_at: newer, attempts: 2)
          raise IOError if outcome == "fails"
        end

        deliver

        expect(reminder.reload).to have_attributes(status: "processing", claimed_at: newer, attempts: 2, sent_at: nil, last_error: nil)
      end
    end

    it "does not undo a cancellation made while it was sending" do
      FlakyMailServer.on_send { RemindersService::Cancel.call(borrowing: borrowing) }

      deliver

      expect(reminder.reload).to have_attributes(status: "cancelled", sent_at: nil)
    end
  end
end
