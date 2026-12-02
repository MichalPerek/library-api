require "rails_helper"

RSpec.describe Borrowing, type: :model do
  describe ".due_date_for" do
    it "is 30 days after the local borrowing day, not the UTC one" do
      # 23:30 UTC on 31 December is already 1 January in Warsaw.
      expect(described_class.due_date_for(Time.utc(2026, 12, 31, 23, 30))).to eq(Date.new(2027, 1, 31))
    end

    it "is not shifted by a daylight saving change" do
      expect(described_class.due_date_for(Time.zone.local(2027, 3, 20, 23, 30))).to eq(Date.new(2027, 4, 19))
    end
  end

  describe "#overdue?" do
    it "starts at local midnight after the due date, and never applies to a returned loan" do
      borrowing = build(:borrowing, due_on: Date.new(2026, 4, 15))

      # 00:00 on 16 April in Warsaw is still 15 April in UTC.
      travel_to(Time.zone.local(2026, 4, 15, 23, 59, 59)) { expect(borrowing).not_to be_overdue }
      travel_to(Time.zone.local(2026, 4, 16)) { expect(borrowing).to be_overdue }

      borrowing.returned_at = Time.zone.local(2026, 4, 20)
      travel_to(Time.zone.local(2026, 4, 21)) { expect(borrowing).not_to be_overdue }
    end
  end

  describe "database constraints" do
    it "allows one active borrowing per book, but any number of returned ones" do
      returned = create(:borrowing, :returned)
      expect { create(:borrowing, :returned, book: returned.book) }.not_to raise_error

      create(:borrowing, book: returned.book)
      expect { create(:borrowing, book: returned.book) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects a return dated before the borrowing" do
      expect { create(:borrowing, returned_at: 1.day.ago) }
        .to raise_error(ActiveRecord::StatementInvalid, /borrowings_returned_after_borrowed/)
    end
  end
end
