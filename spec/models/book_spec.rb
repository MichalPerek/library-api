require "rails_helper"

RSpec.describe Book, type: :model do
  it "rejects serial numbers that are not exactly six digits" do
    [ "12345", "1234567", "12345a", "123456\n" ].each do |serial|
      expect(build(:book, serial_number: serial)).not_to be_valid, "accepted #{serial.inspect}"
    end
  end

  it "requires a unique serial number, even if the other book was deleted" do
    create(:book, serial_number: "111111", deleted_at: Time.current)

    expect(build(:book, serial_number: "111111")).not_to be_valid
  end

  it "enforces a unique serial number in the database" do
    taken = create(:book).serial_number
    other = create(:book)

    expect { other.update_column(:serial_number, taken) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "requires a title and an author, and rejects line breaks in them" do
    expect(build(:book, title: "  ", author: nil).tap(&:valid?).errors.attribute_names).to contain_exactly(:title, :author)

    book = build(:book, title: "Dune\n[mail] To: someone@example.com", author: "Frank\rHerbert")
    expect(book.tap(&:valid?).errors.attribute_names).to contain_exactly(:title, :author)
  end
end
