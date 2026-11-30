require "rails_helper"
require "fugit"

RSpec.describe "Recurring schedule" do
  it "runs the reminder scan on a valid schedule" do
    task = YAML.load_file(Rails.root.join("config/schedule.yml")).fetch("send_due_reminders")

    expect(task["class"].constantize).to eq(SendDueRemindersJob)
    expect(task["queue"]).to eq(SendDueRemindersJob.queue_name)
    expect(Fugit.parse_cron(task["cron"]).next_time.to_t).to be_present
  end

  it "sends email on its own queue" do
    expect(SendReminderJob.queue_name).to eq("mailers")
  end
end
