require "rails_helper"

RSpec.describe "Recurring schedule" do
  # As Solid Queue's scheduler reads it.
  let(:task) do
    options = YAML.load_file(Rails.root.join("config/recurring.yml")).fetch("send_due_reminders")
    SolidQueue::RecurringTask.from_configuration("send_due_reminders", **options.symbolize_keys)
  end

  it "runs the scan on its own job class and queue" do
    expect(task).to be_valid
    expect(task.class_name.constantize).to eq(SendDueRemindersJob)
    expect(task.queue_name).to eq(SendDueRemindersJob.queue_name)
  end

  it "scans every 30 minutes, all day" do
    midnight = Time.zone.local(2027, 6, 15)
    runs = [ midnight ]
    runs << task.next_time_after(runs.last) while runs.last < midnight + 1.day

    expect(runs.each_cons(2).map { |earlier, later| later - earlier }.uniq).to eq([ 30.minutes ])
  end
end
