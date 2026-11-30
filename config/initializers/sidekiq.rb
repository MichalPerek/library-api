Sidekiq::Cron.configure do |config|
  # A worker restarting around a scheduled time still runs that tick if it is
  # back within this many seconds.
  config.reschedule_grace_period = 600
end
