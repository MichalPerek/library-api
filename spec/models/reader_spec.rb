require "rails_helper"

RSpec.describe Reader, type: :model do
  it "requires a six-digit card number" do
    expect(build(:reader, card_number: "12345")).not_to be_valid
  end

  it "stores the email trimmed and lowercased, and treats emails differing only in case as duplicates" do
    create(:reader, email: "  Ada@Example.COM ")

    expect(Reader.sole.email).to eq("ada@example.com")
    expect(build(:reader, email: "ADA@example.com")).not_to be_valid
  end

  it "rejects a malformed email, including one that the mail library would rewrite" do
    [ "not-an-email", "=?utf-8?q?ada?=@example.com" ].each do |email|
      expect(build(:reader, email: email)).not_to be_valid, "accepted #{email.inspect}"
    end
  end

  it "rejects a name with a line break or other control character" do
    [ "Ada\nLovelace", "Ada\e[2J" ].each do |name|
      expect(build(:reader, name: name)).not_to be_valid, "accepted #{name.inspect}"
    end
  end

  it "enforces a unique card number, and a unique email ignoring case, in the database" do
    taken = create(:reader, email: "ada@example.com")
    other = create(:reader)

    expect { Reader.transaction(requires_new: true) { other.update_column(:card_number, taken.card_number) } }
      .to raise_error(ActiveRecord::RecordNotUnique)
    expect { Reader.transaction(requires_new: true) { other.update_column(:email, "ADA@example.com") } }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end
end
