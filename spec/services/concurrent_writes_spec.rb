require "rails_helper"

# What callers see when requests race: who wins, and that the data stays consistent.
# No test transaction, so that threads can see each other's data.
RSpec.describe "Concurrent writes" do
  self.use_transactional_tests = false

  let!(:book) { create(:book) }
  let!(:readers) { create_list(:reader, 4) }

  after do
    Reminder.delete_all
    Borrowing.delete_all
    Book.delete_all
    Reader.delete_all
  end

  # Each call loads its own copy of the book, as separate requests do.
  def borrow(reader, target = Book.find(book.id))
    BorrowingsService::Create.call(book: target, reader: reader)
  end

  def give_back(loan)
    BorrowingsService::Return.call(book: Book.find(book.id), borrowing_id: loan.id)
  end

  def delete
    BooksService::Delete.call(book: Book.find(book.id))
  end

  # Starts the actions together. Each result is :ok or the error code a client would get.
  def race(*actions)
    barrier = Concurrent::CyclicBarrier.new(actions.size)

    actions.map do |action|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          barrier.wait
          action.call
          :ok
        rescue LibraryError => error
          error.code
        end
      end
    end.map(&:value)
  end

  describe "borrowing and returning" do
    it "lets only one of several simultaneous borrowers get the book" do
      results = race(*readers.map { |reader| -> { borrow(reader) } })

      expect(results).to contain_exactly(:ok, *[ "book_already_borrowed" ] * 3)
      expect(book.borrowings.active.count).to eq(1)
    end

    it "lets simultaneous returns of one loan set the return time once" do
      loan = borrow(readers.first)
      seen = Queue.new

      results = race(*Array.new(4) { -> { seen << give_back(loan).returned_at } })

      expect(results).to eq([ :ok ] * 4)
      expect(Array.new(4) { seen.pop }.uniq).to eq([ loan.reload.returned_at ])
    end
  end

  describe "deleting" do
    it "never leaves a deleted book on loan" do
      results = race(-> { borrow(readers.first) }, -> { delete })

      expect(results.count(:ok)).to eq(1)
      expect(book.reload.deleted? && book.borrowings.active.exists?).to be(false)
    end
  end
end
