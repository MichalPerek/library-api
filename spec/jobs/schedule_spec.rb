require "rails_helper"
require "fugit"

RSpec.describe "Recurring schedule" do
  it "runs the reminder job on a valid schedule in development" do
    task = Rails.application.config_for(:recurring, env: "development").fetch(:send_due_reminders)

    expect(task[:class].constantize).to eq(SendDueRemindersJob)
    expect(Fugit.parse(task[:schedule]).next_time.to_t).to be_present
  end
end
