class ApplicationMailer < ActionMailer::Base
  default from: "library@example.com"
  layout "mailer"

  after_deliver :log_payload

  private

  # No real mail is sent, so the payload is written to the log instead.
  def log_payload
    Rails.logger.info(<<~LOG)
      [mail] To: #{message.to.join(", ")}
      [mail] Subject: #{message.subject}
      #{message.body.decoded.strip.indent(2)}
    LOG
  end
end
