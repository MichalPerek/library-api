require "rails_helper"

RSpec.describe "Reminder lifecycle around a borrowing" do
  let(:book) { create(:book) }
  let(:reader) { create(:reader) }

  def borrow
    BorrowingsService::Create.call(book: book, reader: reader)
  end

  def give_back(borrowing)
    BorrowingsService::Return.call(book: book, borrowing_id: borrowing.id)
  end

  describe "borrowing" do
    it "schedules both reminders, in the first hours of three days before the due date and of the due date" do
      travel_to Time.zone.local(2026, 11, 1, 12) do
        borrowing = borrow

        expect(borrowing.due_on).to eq(Date.new(2026, 12, 1))
        early_hours = ->(day) { be_between(day.in_time_zone, day.in_time_zone + Reminder::SEND_SPREAD) }
        expect(borrowing.reminders.order(:kind).pluck(:kind, :status, :scheduled_at)).to match([
          [ "due_soon", "pending", early_hours.(Date.new(2026, 11, 28)) ],
          [ "due_today", "pending", early_hours.(Date.new(2026, 12, 1)) ]
        ])
      end
    end

    it "creates neither the borrowing nor a reminder when a reminder cannot be saved" do
      allow(RemindersService::Schedule).to receive(:call).and_wrap_original do |_, borrowing:|
        borrowing.reminders.create!(kind: "due_soon", scheduled_at: Time.current)
        raise ActiveRecord::StatementInvalid, "the second reminder failed"
      end

      expect { borrow }.to raise_error(ActiveRecord::StatementInvalid)

      expect(Borrowing.count).to eq(0)
      expect(Reminder.count).to eq(0)
    end
  end

  describe "returning" do
    it "cancels what is still to be sent, including a reminder a worker is sending, and keeps the rest as it was" do
      borrowing = borrow
      borrowing.reminders.find_by!(kind: "due_soon").update!(status: "sent", sent_at: 1.hour.ago)
      borrowing.reminders.find_by!(kind: "due_today").update!(status: "processing", claimed_at: Time.current)

      give_back(borrowing)

      expect(borrowing.reminders.order(:kind).pluck(:kind, :status)).to eq([ %w[ due_soon sent ], %w[ due_today cancelled ] ])
    end

    it "returns the book and cancels the reminders together, or neither" do
      borrowing = borrow
      allow(RemindersService::Cancel).to receive(:call).and_raise(ActiveRecord::StatementInvalid)

      expect { give_back(borrowing) }.to raise_error(ActiveRecord::StatementInvalid)

      expect(borrowing.reload.returned_at).to be_nil
      expect(borrowing.reminders.pluck(:status)).to all(eq("pending"))
    end
  end
end
