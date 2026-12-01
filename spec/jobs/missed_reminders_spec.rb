require "rails_helper"

RSpec.describe ReportMissedRemindersJob, type: :job do
  before do
    travel_to Time.zone.local(2026, 12, 10, 9, 5)
    allow(Rails.logger).to receive(:error)
  end

  def loan(due_on:, **attributes)
    create(:borrowing, borrowed_at: (due_on - 30).in_time_zone, due_on: due_on, **attributes)
  end

  def expect_report(borrowing, kind)
    expect(Rails.logger).to have_received(:error).with(
      "[reminders] not recorded as sent: borrowing_id=#{borrowing.id} kind=#{kind} due_on=#{borrowing.due_on}"
    )
  end

  it "logs a due date reminder that was not sent by the end of that day" do
    missed = loan(due_on: Date.new(2026, 12, 9), due_soon_reminder_sent_at: 4.days.ago)

    described_class.perform_now

    expect_report missed, "due_today"
    expect(Rails.logger).to have_received(:error).once
  end

  it "logs an early reminder once the due date has arrived" do
    missed = loan(due_on: Date.new(2026, 12, 10))

    described_class.perform_now

    expect_report missed, "due_soon"
    expect(Rails.logger).to have_received(:error).once
  end

  it "ignores reminders that were sent, can still be sent, or belong to returned books" do
    loan(due_on: Date.new(2026, 12, 9), due_soon_reminder_sent_at: 4.days.ago, due_date_reminder_sent_at: 1.day.ago)
    loan(due_on: Date.new(2026, 12, 10), due_soon_reminder_sent_at: 3.days.ago)
    loan(due_on: Date.new(2026, 12, 11))
    loan(due_on: Date.new(2026, 12, 9), returned_at: 1.hour.ago)

    described_class.perform_now

    expect(Rails.logger).not_to have_received(:error)
  end

  it "repeats the report for a week, so a skipped run is made up later" do
    oldest = loan(due_on: Date.new(2026, 12, 3), due_soon_reminder_sent_at: 10.days.ago)
    loan(due_on: Date.new(2026, 12, 2), due_soon_reminder_sent_at: 11.days.ago)

    described_class.perform_now

    expect_report oldest, "due_today"
    expect(Rails.logger).to have_received(:error).once
  end

  it "logs a reminder whose job only ran after midnight" do
    late = loan(due_on: Date.new(2026, 12, 9), due_soon_reminder_sent_at: 4.days.ago)

    expect { SendReminderJob.perform_now(late.id, "due_today") }
      .not_to change { ActionMailer::Base.deliveries.size }
    described_class.perform_now

    expect_report late, "due_today"
  end
end
