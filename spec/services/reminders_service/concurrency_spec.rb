require "rails_helper"

# No test transaction, so that threads can see each other's data.
RSpec.describe "Concurrent reminder delivery" do
  self.use_transactional_tests = false

  let!(:borrowing) { create(:borrowing, borrowed_at: Time.zone.local(2026, 11, 1, 12)) }
  let!(:reminder) { create(:reminder, borrowing: borrowing, kind: "due_soon", scheduled_at: Time.zone.local(2026, 11, 28)) }

  before { travel_to Time.zone.local(2026, 11, 28, 9) }

  after do
    travel_back
    Reminder.delete_all
    Borrowing.delete_all
    Book.delete_all
    Reader.delete_all
  end

  def race(*actions)
    barrier = Concurrent::CyclicBarrier.new(actions.size)

    actions.map do |action|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          barrier.wait
          action.call
        end
      end
    end.each(&:join)
  end

  def deliver
    -> { RemindersService::Deliver.call(reminder_id: reminder.id) }
  end

  it "sends once, however many workers get the same job, and however often it runs again" do
    2.times { race(*Array.new(4) { deliver }) }

    expect(ActionMailer::Base.deliveries.size).to eq(1)
    expect(reminder.reload).to have_attributes(status: "sent", attempts: 1)
  end

  it "lets only one worker take over an abandoned reminder" do
    reminder.update!(status: "processing", claimed_at: 11.minutes.ago, attempts: 1)

    race(*Array.new(4) { deliver })

    expect(ActionMailer::Base.deliveries.size).to eq(1)
    expect(reminder.reload).to have_attributes(status: "sent", attempts: 2)
  end

  it "ends sent or cancelled, never stuck, when a return arrives while a worker starts" do
    cancel = -> { RemindersService::Cancel.call(borrowing: Borrowing.find(borrowing.id)) }

    race(deliver, cancel)

    # Cancelling first stops the email. Cancelling during the send cannot take it
    # back, but a cancelled reminder is never overwritten as sent.
    expect(reminder.reload.status).to eq("cancelled").or eq("sent")
    expect(ActionMailer::Base.deliveries.size).to be <= 1
  end

  it "does not block other writes to the reminder while the email is being sent" do
    other_write = nil
    FlakyMailServer.on_send do
      other_write = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection { Reminder.where(id: reminder.id).update_all(last_error: "noted") }
      end.join(5)
    end

    deliver.call

    expect(other_write).not_to be_nil
    expect(reminder.reload.status).to eq("sent")
  end
end
