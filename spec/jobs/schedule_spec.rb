require "rails_helper"
require "fugit"

RSpec.describe "Recurring schedule" do
  {
    "send_due_reminders" => SendDueRemindersJob,
    "report_missed_reminders" => ReportMissedRemindersJob
  }.each do |name, job|
    it "runs #{name} on a valid schedule" do
      task = YAML.load_file(Rails.root.join("config/schedule.yml")).fetch(name)

      expect(task["class"].constantize).to eq(job)
      expect(task["queue"]).to eq(job.queue_name)
      expect(Fugit.parse_cron(task["cron"]).next_time.to_t).to be_present
    end
  end

  it "sends email on its own queue" do
    expect(SendReminderJob.queue_name).to eq("mailers")
  end
end
