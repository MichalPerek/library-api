require "rails_helper"

RSpec.describe Book, type: :model do
  it "keeps leading zeros in the serial number" do
    expect(create(:book, serial_number: "000123").reload.serial_number).to eq("000123")
  end

  it "rejects serial numbers that are not exactly six digits" do
    [ "12345", "1234567", "12345a", "123456\n", "" ].each do |serial|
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

  it "requires a title and an author" do
    book = build(:book, title: "  ", author: nil)

    expect(book).not_to be_valid
    expect(book.errors.attribute_names).to include(:title, :author)
  end

  it "rejects a title or author with a line break" do
    book = build(:book, title: "Dune\n[mail] To: someone@example.com", author: "Frank\rHerbert")

    expect(book).not_to be_valid
    expect(book.errors.attribute_names).to contain_exactly(:title, :author)
  end

  it "enforces the serial number format in the database" do
    book = build(:book, serial_number: "abc")

    expect { book.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /books_serial_number_format/)
  end

  it "limits the length of the title and author, counted in characters" do
    book = create(:book, title: "ł" * 500, author: "ł" * 255)
    book.assign_attributes(title: "a" * 501, author: "a" * 256)

    expect(book).not_to be_valid
    expect(book.errors.attribute_names).to contain_exactly(:title, :author)
  end

  it "enforces the length limits in the database" do
    book = create(:book)

    { title: 501, author: 256 }.each do |column, length|
      expect { Book.transaction(requires_new: true) { book.update_column(column, "a" * length) } }
        .to raise_error(ActiveRecord::CheckViolation, /books_#{column}_length/)
    end
  end
end
