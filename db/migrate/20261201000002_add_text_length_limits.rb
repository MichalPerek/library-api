class AddTextLengthLimits < ActiveRecord::Migration[8.1]
  def change
    add_check_constraint :books, "char_length(title) <= 500", name: "books_title_length"
    add_check_constraint :books, "char_length(author) <= 255", name: "books_author_length"
    add_check_constraint :readers, "char_length(name) <= 255", name: "readers_name_length"
    add_check_constraint :readers, "char_length(email) <= 254", name: "readers_email_length"
  end
end
