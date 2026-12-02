require "rails_helper"

RSpec.describe Reminder, type: :model do
  it "allows one reminder of each known kind per borrowing" do
    borrowing = create(:borrowing)
    create(:reminder, borrowing: borrowing, kind: "due_soon")

    expect(build(:reminder, borrowing: borrowing, kind: "due_soon")).not_to be_valid
    expect(build(:reminder, borrowing: borrowing, kind: "due_today")).to be_valid
    expect(build(:reminder, kind: "overdue")).not_to be_valid
  end

  describe "database constraints" do
    def save_without_validation(**attributes)
      build(:reminder, **attributes).save!(validate: false)
    end

    it "refuses a second reminder of one kind for a borrowing, even without validation" do
      borrowing = create(:reminder).borrowing

      expect { save_without_validation(borrowing: borrowing) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "refuses a reminder in progress with no claim" do
      expect { save_without_validation(status: "processing", claimed_at: nil) }
        .to raise_error(ActiveRecord::StatementInvalid, /reminders_processing_has_claim/)
    end

    it "refuses a sent reminder with no send time, and a send time on an unsent one" do
      expect { save_without_validation(status: "sent", sent_at: nil) }
        .to raise_error(ActiveRecord::StatementInvalid, /reminders_sent_has_sent_at/)
      expect { save_without_validation(status: "pending", sent_at: Time.current) }
        .to raise_error(ActiveRecord::StatementInvalid, /reminders_sent_has_sent_at/)
    end
  end

  describe ".due" do
    let(:now) { Time.zone.local(2026, 11, 28, 9) }

    it "finds pending reminders whose time has come" do
      ready = create(:reminder, scheduled_at: now)
      create(:reminder, scheduled_at: now + 1.second)

      expect(described_class.due(now)).to contain_exactly(ready)
    end

    it "finds a reminder in progress only after its claim has expired" do
      abandoned = create(:reminder, status: "processing", claimed_at: now - Reminder::CLAIM_TIMEOUT)
      create(:reminder, status: "processing", claimed_at: now - Reminder::CLAIM_TIMEOUT + 1.second)

      expect(described_class.due(now)).to contain_exactly(abandoned)
    end

    it "leaves out finished reminders" do
      %w[ sent cancelled failed ].each do |status|
        create(:reminder, status: status, scheduled_at: now - 1.day, sent_at: (now if status == "sent"))
      end

      expect(described_class.due(now)).to be_empty
    end
  end

  describe ".first_send_at" do
    it "starts three days before the due date, and on it, between local midnight and 05:00" do
      due_on = Date.new(2026, 12, 1)

      expect(described_class.first_send_at(due_on, "due_soon", spread: 0)).to eq(Time.zone.local(2026, 11, 28))
      expect(described_class.first_send_at(due_on, "due_today", spread: 0)).to eq(Time.zone.local(2026, 12, 1))
      expect(described_class.first_send_at(due_on, "due_today", spread: 1)).to eq(Time.zone.local(2026, 12, 1, 5))
    end

    it "follows local midnight across a daylight saving change" do
      # Clocks go forward on 28 March 2027, so local midnight is 22:00 UTC the evening before.
      expect(described_class.first_send_at(Date.new(2027, 3, 29), "due_today", spread: 0).utc).to eq(Time.utc(2027, 3, 28, 22))
      expect(described_class.first_send_at(Date.new(2027, 3, 29), "due_soon", spread: 0).utc).to eq(Time.utc(2027, 3, 25, 23))
    end
  end

  describe ".retry_delay" do
    it "doubles with every attempt, plus up to a fifth more" do
      expect((1..5).map { |attempt| described_class.retry_delay(attempt, jitter: 0) }).to eq([ 15.minutes, 30.minutes, 1.hour, 2.hours, 4.hours ])
      expect(described_class.retry_delay(1, jitter: 1)).to eq(18.minutes)
    end

    it "lets every attempt happen on the day it is due, even with the longest waits" do
      scan_interval = 30.minutes
      # The latest first send, then each wait rounded up to the next scan.
      last_attempt_at = described_class::SEND_SPREAD + scan_interval + (1...described_class::MAX_ATTEMPTS).sum do |attempt|
        described_class.retry_delay(attempt, jitter: 1) + scan_interval
      end

      expect(last_attempt_at).to be < 1.day
    end
  end
end
