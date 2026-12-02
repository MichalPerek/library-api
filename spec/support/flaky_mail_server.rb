require "mail"

# A mail server that a spec can break or watch. Delivery problems then reach the
# code as real errors from the delivery method, with no stubs on the mailer.
class FlakyMailServer < Mail::TestMailer
  class << self
    def down(error = IOError.new("connection reset"))
      @while_sending = -> { raise error }
    end

    def up
      @while_sending = nil
    end

    # Runs inside the send, as other processes would run while a slow server answers.
    def on_send(&action)
      @while_sending = action
    end

    def while_sending
      @while_sending&.call
    end
  end

  def deliver!(mail)
    self.class.while_sending
    super
  end
end

ActionMailer::Base.add_delivery_method :flaky, FlakyMailServer

RSpec.configure do |config|
  config.before do
    ActionMailer::Base.delivery_method = :flaky
    FlakyMailServer.up
    ActionMailer::Base.deliveries.clear
  end
end
