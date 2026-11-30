require "rails_helper"

RSpec.describe Borrowing, type: :model do
  describe ".due_date_for" do
    it "is 30 days after the local borrowing day, not the UTC one" do
      # 23:30 UTC on 31 December is already 1 January in Warsaw.
      expect(described_class.due_date_for(Time.utc(2026, 12, 31, 23, 30))).to eq(Date.new(2027, 1, 31))
    end

    it "is not shifted by a daylight saving change" do
      borrowed_at = Time.zone.local(2027, 3, 20, 23, 30)

      expect(described_class.due_date_for(borrowed_at)).to eq(Date.new(2027, 4, 19))
    end
  end

  describe "#overdue?" do
    it "starts the day after the due date" do
      borrowing = build(:borrowing, due_on: Date.current)
      expect(borrowing).not_to be_overdue

      travel 1.day
      expect(borrowing).to be_overdue
    end

    it "is false once the book is returned" do
      expect(build(:borrowing, :returned, due_on: 1.day.ago.to_date)).not_to be_overdue
    end
  end

  describe "database constraints" do
    it "allows only one active borrowing per book" do
      book = create(:borrowing).book

      expect { create(:borrowing, book: book) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "allows any number of returned borrowings" do
      book = create(:borrowing, :returned).book

      expect { create(:borrowing, :returned, book: book) }.not_to raise_error
    end

    it "rejects a return dated before the borrowing" do
      expect { create(:borrowing, returned_at: 1.day.ago) }
        .to raise_error(ActiveRecord::StatementInvalid, /borrowings_returned_after_borrowed/)
    end
  end
end
