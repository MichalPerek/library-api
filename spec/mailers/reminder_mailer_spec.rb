require "rails_helper"

RSpec.describe ReminderMailer, type: :mailer do
  let(:borrowing) { create(:borrowing, borrowed_at: Time.zone.local(2026, 11, 1, 12)) }

  it "tells the reader when a book is due soon, and when it is due today" do
    soon = described_class.with(borrowing: borrowing).due_soon
    today = described_class.with(borrowing: borrowing).due_today

    expect(soon.to).to eq([ borrowing.reader.email ])
    expect(soon.subject).to include(borrowing.book.title, "December 01, 2026")
    expect(soon.body.decoded).to include(borrowing.reader.name, borrowing.book.title, borrowing.book.serial_number)
    expect(today.subject).to include(borrowing.book.title, "due today")
  end

  it "logs the payload on delivery" do
    allow(Rails.logger).to receive(:info).and_call_original

    described_class.with(borrowing: borrowing).due_today.deliver_now

    expect(Rails.logger).to have_received(:info).with(a_string_including("[mail] To: #{borrowing.reader.email}"))
  end
end
