class SendReminderJob < ApplicationJob
  queue_as :mailers

  # One job per reminder at a time: while one waits or runs, another for the
  # same reminder is discarded, so a backlog is not queued again by every scan.
  # Only an optimisation: the claim in RemindersService::Deliver is what makes a
  # reminder go out once. The lock ends when the job finishes or fails, or, if
  # it never does (its rows deleted by hand), at the dispatcher's next cleanup
  # after `duration`. A job that waits longer than that may get a twin, and
  # whichever runs second finds nothing to claim.
  limits_concurrency to: 1, key: ->(reminder_id) { reminder_id }, duration: 30.minutes, on_conflict: :discard

  def perform(reminder_id)
    RemindersService::Deliver.call(reminder_id: reminder_id)
  end
end
