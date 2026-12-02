require "rails_helper"

RSpec.describe "Seeds" do
  it "can run repeatedly and leaves one loan due soon, one due today and reminders for each" do
    2.times { Rails.application.load_seed }

    expect(Book.count).to eq(4)
    expect(Borrowing.count).to eq(3)
    expect(Reminder.count).to eq(6)
    # Reminders that are due and not yet too late: the other four are given up on at the first scan.
    sendable = Reminder.due.select { |reminder| Time.current < reminder.window_ends_at }
    expect(sendable.map(&:kind).sort).to eq(%w[ due_soon due_today ])
  end
end
