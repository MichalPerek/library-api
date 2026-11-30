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

  # Holds a lock on the book from another connection while the block runs. It is
  # the weakest row lock, which conflicts only with FOR UPDATE. Inserts and
  # updates get past it, so an operation waits only if it takes the book lock.
  def while_book_is_locked
    locked = Queue.new
    release = Queue.new
    holder = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        Book.transaction do
          Book.lock("FOR KEY SHARE").find(book.id)
          locked << true
          release.pop
        end
      end
    end
    locked.pop

    connection = ActiveRecord::Base.connection
    previous = connection.select_value("SHOW lock_timeout")
    connection.execute("SET lock_timeout = '200ms'")
    yield
  ensure
    release << true
    holder&.join
    connection&.execute("SET lock_timeout = #{connection.quote(previous)}") if previous
  end

  describe "taking the book lock" do
    it "happens when borrowing" do
      while_book_is_locked do
        expect { Book.find(book.id).borrow!(readers.first) }.to raise_error(ActiveRecord::LockWaitTimeout)
      end
    end

    it "happens when returning" do
      borrowing = book.borrow!(readers.first)

      while_book_is_locked do
        expect { Book.find(book.id).return_book!(borrowing.id) }.to raise_error(ActiveRecord::LockWaitTimeout)
      end
    end

    it "happens when deleting" do
      while_book_is_locked do
        expect { Book.find(book.id).soft_delete! }.to raise_error(ActiveRecord::LockWaitTimeout)
      end
    end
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
