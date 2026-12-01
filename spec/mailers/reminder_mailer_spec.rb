require "rails_helper"

RSpec.describe ReminderMailer, type: :mailer do
  let(:borrowing) { create(:borrowing, borrowed_at: Time.zone.local(2026, 11, 1, 12)) }

  it "tells the reader when a book is due soon" do
    mail = described_class.with(borrowing: borrowing).due_soon

    expect(mail.to).to eq([ borrowing.reader.email ])
    expect(mail.subject).to include(borrowing.book.title, "December 01, 2026")
    expect(mail.body.decoded).to include(borrowing.reader.name, borrowing.book.title, borrowing.book.serial_number)
  end

  it "tells the reader when a book is due today" do
    mail = described_class.with(borrowing: borrowing).due_today

    expect(mail.subject).to include(borrowing.book.title, "due today")
    expect(mail.body.decoded).to include(borrowing.book.title)
  end

  it "logs the payload on delivery" do
    allow(Rails.logger).to receive(:info).and_call_original

    described_class.with(borrowing: borrowing).due_today.deliver_now

    expect(Rails.logger).to have_received(:info).with(a_string_including("[mail] To: #{borrowing.reader.email}"))
  end
end
