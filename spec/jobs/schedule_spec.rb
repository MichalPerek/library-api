require "rails_helper"
require "fugit"

RSpec.describe "Recurring schedule" do
  {
    "send_due_reminders" => SendDueRemindersJob,
    "report_missed_reminders" => ReportMissedRemindersJob
  }.each do |name, job|
    it "runs #{name} every day" do
      task = YAML.load_file(Rails.root.join("config/schedule.yml")).fetch(name)

      expect(task["class"].constantize).to eq(job)
      expect(task["queue"]).to eq(job.queue_name)
      first_run = Fugit.parse_cron(task["cron"]).next_time(Time.zone.local(2027, 6, 15))
      expect(first_run.to_t).to be < Time.zone.local(2027, 6, 16)
    end
  end

  it "sends email on its own queue" do
    expect(SendReminderJob.queue_name).to eq("mailers")
  end
end
