require "rails_helper"

# Real threads on separate database connections. Test transactions are disabled,
# otherwise the threads could not see each other's data.
RSpec.describe Book, "under concurrent access", type: :model do
  self.use_transactional_tests = false

  let!(:book) { create(:book) }
  let!(:readers) { create_list(:reader, 4) }

  after do
    Borrowing.delete_all
    Book.delete_all
    Reader.delete_all
  end

  # Starts all actions at the same moment and returns what each one ended with.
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

  it "lets only one of several simultaneous borrowers get the book" do
    results = race(*readers.map { |reader| -> { Book.find(book.id).borrow!(reader) } })

    expect(results).to contain_exactly(:ok, *[ "book_already_borrowed" ] * 3)
    expect(book.borrowings.active.count).to eq(1)
  end

  it "never leaves a deleted book on loan" do
    results = race(
      -> { Book.find(book.id).borrow!(readers.first) },
      -> { Book.find(book.id).soft_delete! }
    )

    expect(results.count(:ok)).to eq(1)
    expect(book.reload.deleted? && book.borrowings.active.exists?).to be(false)
  end
end
