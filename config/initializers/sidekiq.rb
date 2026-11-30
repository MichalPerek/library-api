Sidekiq::Cron.configure do |config|
  # Seconds within which a tick missed during a restart still runs.
  config.reschedule_grace_period = 600
end
