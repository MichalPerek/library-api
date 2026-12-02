class ApplicationJob < ActiveJob::Base
  # Otherwise a worker could pick up a job before its data is committed.
  self.enqueue_after_transaction_commit = true

  # No retries here, and Active Job retries nothing unless told to. A reminder's
  # own attempts and next time are in its row, and the next scan queues whatever
  # is still due, so a job that fails, is lost or dies only delays its reminder.
  # Solid Queue keeps a failed job, with its error, in solid_queue_failed_executions.
end
