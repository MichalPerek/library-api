require "rails_helper"

# On Solid Queue itself rather than the test adapter. Its jobs are rows in the
# database, rolled back with everything else after each example.
RSpec.describe SendReminderJob do
  around do |example|
    test_adapter = described_class.queue_adapter
    described_class.queue_adapter = :solid_queue
    example.run
  ensure
    described_class.queue_adapter = test_adapter
  end

  def queued_reminder_ids
    SolidQueue::Job.where(class_name: described_class.name).flat_map { |job| job.arguments["arguments"] }
  end

  it "queues a reminder once while its job waits, however often it is queued" do
    waiting, other = create_list(:reminder, 2, scheduled_at: 1.hour.ago)

    2.times { SendDueRemindersJob.perform_now }
    described_class.perform_later(waiting.id)

    expect(queued_reminder_ids).to contain_exactly(waiting.id, other.id)
  end
end
