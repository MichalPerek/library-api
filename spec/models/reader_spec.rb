require "rails_helper"

RSpec.describe Reader, type: :model do
  it "requires a six-digit card number" do
    expect(build(:reader, card_number: "12345")).not_to be_valid
  end

  it "stores the email trimmed and lowercased" do
    expect(create(:reader, email: "  Ada@Example.COM ").email).to eq("ada@example.com")
  end

  it "treats emails differing only in case as duplicates" do
    create(:reader, email: "ada@example.com")

    expect(build(:reader, email: "ADA@example.com")).not_to be_valid
  end

  it "checks email uniqueness in a way the index can serve" do
    queries = []
    listener = ->(*, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(listener, "sql.active_record") { build(:reader).valid? }

    expect(queries.grep(/"readers"\."email"/)).to all(match(/LOWER\("readers"\."email"\)/i))
    expect(queries.grep(/LOWER\("readers"\."email"\)/i)).not_to be_empty
  end

  it "rejects a malformed email" do
    expect(build(:reader, email: "not-an-email")).not_to be_valid
  end

  it "enforces email uniqueness in the database, ignoring case" do
    create(:reader, email: "ada@example.com")
    other = create(:reader)

    expect { other.update_column(:email, "ADA@example.com") }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
