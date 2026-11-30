require "rails_helper"

RSpec.describe "Seeds" do
  it "can run repeatedly and leaves one loan due soon and one due today" do
    2.times { Rails.application.load_seed }

    expect(Book.count).to eq(4)
    expect(Borrowing.count).to eq(3)
    expect(Borrowing.awaiting_reminder("due_soon").count).to eq(1)
    expect(Borrowing.awaiting_reminder("due_today").count).to eq(1)
  end
end
