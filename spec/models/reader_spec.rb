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

  it "rejects addresses that the mail library would rewrite or fail on" do
    [ "=?utf-8?q?ada?=@example.com", "a=?utf-8?q?da?=@example.com", "..@example.com", ".@example.com" ].each do |email|
      expect(build(:reader, email: email)).not_to be_valid, "accepted #{email.inspect}"
    end
  end

  it "rejects a name with a line break or other control character" do
    [ "Ada\nLovelace", "Ada\tLovelace", "Ada\e[2J" ].each do |name|
      expect(build(:reader, name: name)).not_to be_valid, "accepted #{name.inspect}"
    end
  end

  it "enforces email uniqueness in the database, ignoring case" do
    create(:reader, email: "ada@example.com")
    other = create(:reader)

    expect { other.update_column(:email, "ADA@example.com") }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "enforces a unique card number in the database" do
    taken = create(:reader).card_number
    other = create(:reader)

    expect { other.update_column(:card_number, taken) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "limits the length of the name and email" do
    reader = create(:reader, name: "ł" * 255, email: "#{"a" * 242}@example.com")
    reader.assign_attributes(name: "a" * 256, email: "#{"a" * 243}@example.com")

    expect(reader).not_to be_valid
    expect(reader.errors.attribute_names).to contain_exactly(:name, :email)
  end

  it "enforces the length limits in the database" do
    reader = create(:reader)

    { name: 256, email: 255 }.each do |column, length|
      expect { Reader.transaction(requires_new: true) { reader.update_column(column, "a" * length) } }
        .to raise_error(ActiveRecord::CheckViolation, /readers_#{column}_length/)
    end
  end
end
