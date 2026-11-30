require "rails_helper"

RSpec.describe "Due date reminders", type: :job do
  include ActiveJob::TestHelper

  # Borrowed on 1 November, so due on 1 December.
  let!(:borrowing) { create(:borrowing, borrowed_at: Time.zone.local(2026, 11, 1, 12)) }

  def run_on(month, day, hour: 9)
    travel_to Time.zone.local(2026, month, day, hour) do
      perform_enqueued_jobs { SendDueRemindersJob.perform_now }
    end
  end

  def subjects
    ActionMailer::Base.deliveries.map(&:subject)
  end

  before { ActionMailer::Base.deliveries.clear }

  it "sends nothing four days before the due date" do
    run_on 11, 27

    expect(subjects).to be_empty
  end

  it "reminds three days before and again on the due date" do
    run_on 11, 28
    expect(subjects).to contain_exactly(a_string_including("is due on"))

    run_on 12, 1
    expect(subjects.last).to include("due today")
    expect(subjects.size).to eq(2)
  end

  it "does not send the same reminder twice" do
    run_on 11, 28, hour: 9
    run_on 11, 28, hour: 10
    run_on 11, 29

    expect(subjects.size).to eq(1)
    expect(borrowing.reload.due_soon_reminder_sent_at).to be_present
  end

  it "catches up on the early reminder after downtime" do
    run_on 11, 30

    expect(subjects).to contain_exactly(a_string_including("is due on"))
  end

  it "sends nothing once the due date has passed" do
    run_on 12, 2

    expect(subjects).to be_empty
  end

  it "does not remind about a returned book" do
    borrowing.update!(returned_at: Time.zone.local(2026, 11, 20))

    run_on 11, 28

    expect(subjects).to be_empty
  end

  it "does not send if the book is returned after the job was enqueued" do
    travel_to Time.zone.local(2026, 11, 28, 9) do
      SendDueRemindersJob.perform_now
      borrowing.book.return_book!(borrowing.id)
      perform_enqueued_jobs
    end

    expect(subjects).to be_empty
  end

  it "skips a reminder another worker is sending" do
    travel_to Time.zone.local(2026, 11, 28, 9) do
      borrowing.update!(due_soon_reminder_claimed_at: 1.minute.ago)
      SendReminderJob.perform_now(borrowing.id, "due_soon")
    end

    expect(subjects).to be_empty
  end

  it "takes over a reminder whose worker died while sending" do
    travel_to Time.zone.local(2026, 11, 28, 9) do
      borrowing.update!(due_soon_reminder_claimed_at: 11.minutes.ago)
      SendReminderJob.perform_now(borrowing.id, "due_soon")
    end

    expect(subjects.size).to eq(1)
  end

  it "holds no transaction open while sending" do
    outside = ActiveRecord::Base.connection.open_transactions
    during = nil
    allow_any_instance_of(ActionMailer::MessageDelivery).to receive(:deliver_now) do
      during = ActiveRecord::Base.connection.open_transactions
    end

    travel_to(Time.zone.local(2026, 11, 28, 9)) { SendReminderJob.perform_now(borrowing.id, "due_soon") }

    expect(during).to eq(outside)
  end

  it "releases the claim when the worker is interrupted" do
    allow_any_instance_of(ActionMailer::MessageDelivery).to receive(:deliver_now).and_raise(Interrupt)

    travel_to Time.zone.local(2026, 11, 28, 9) do
      expect { SendReminderJob.perform_now(borrowing.id, "due_soon") }.to raise_error(Interrupt)
    end

    expect(borrowing.reload.due_soon_reminder_claimed_at).to be_nil
  end

  it "leaves the reminder unsent and retries when delivery fails" do
    allow_any_instance_of(ActionMailer::MessageDelivery).to receive(:deliver_now).and_raise(IOError)

    travel_to Time.zone.local(2026, 11, 28, 9) do
      SendReminderJob.perform_now(borrowing.id, "due_soon")
    end

    expect(borrowing.reload).to have_attributes(due_soon_reminder_sent_at: nil, due_soon_reminder_claimed_at: nil)
    expect(SendReminderJob).to have_been_enqueued
  end
end
