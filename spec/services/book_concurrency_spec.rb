require "rails_helper"

# No test transaction, so that threads can see each other's data.
RSpec.describe "Concurrent writes to one book" do
  self.use_transactional_tests = false

  let!(:book) { create(:book) }
  let!(:readers) { create_list(:reader, 4) }

  after do
    Borrowing.delete_all
    Book.delete_all
    Reader.delete_all
  end

  # Each call loads its own copy of the book, as separate requests do.
  def borrow(reader, target = Book.find(book.id))
    Borrowings::Create.call(book: target, reader: reader)
  end

  def give_back(loan, target = Book.find(book.id))
    Borrowings::Return.call(book: target, borrowing_id: loan.id)
  end

  def delete(target = Book.find(book.id))
    Books::Delete.call(book: target)
  end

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

  # FOR KEY SHARE conflicts only with FOR UPDATE, so an operation waits here
  # only if it takes the book lock itself.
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
        expect { borrow(readers.first) }.to raise_error(ActiveRecord::LockWaitTimeout)
      end
    end

    it "happens when returning" do
      borrowing = borrow(readers.first)

      while_book_is_locked do
        expect { give_back(borrowing) }.to raise_error(ActiveRecord::LockWaitTimeout)
      end
    end

    it "happens when deleting" do
      while_book_is_locked do
        expect { delete }.to raise_error(ActiveRecord::LockWaitTimeout)
      end
    end
  end

  it "lets only one of several simultaneous borrowers get the book" do
    results = race(*readers.map { |reader| -> { borrow(reader) } })

    expect(results).to contain_exactly(:ok, *[ "book_already_borrowed" ] * 3)
    expect(book.borrowings.active.count).to eq(1)
  end

  it "sees a return that finished while it waited for the lock" do
    loan = borrow(readers.first)
    # Another return gets in just before this one takes the lock.
    allow(book).to receive(:lock!).and_wrap_original do |lock, *args|
      give_back(loan)
      lock.call(*args)
    end

    expect { give_back(loan, book) }.to raise_error(LibraryError::BookNotBorrowed)
  end

  it "never leaves a deleted book on loan" do
    results = race(
      -> { borrow(readers.first) },
      -> { delete }
    )

    expect(results.count(:ok)).to eq(1)
    expect(book.reload.deleted? && book.borrowings.active.exists?).to be(false)
  end

  %i[ repeatable_read serializable ].each do |isolation|
    it "refuses a delete in a #{isolation} transaction that cannot see a newer loan" do
      delete_with_old_snapshot = lambda do
        Book.transaction(isolation: isolation) do
          stale = Book.find(book.id) # the first read fixes the snapshot
          Thread.new do
            ActiveRecord::Base.connection_pool.with_connection { borrow(readers.first) }
          end.join
          delete(stale)
        end
      end

      expect(&delete_with_old_snapshot).to raise_error(ActiveRecord::SerializationFailure)
      expect(book.reload).not_to be_deleted
      expect(book.borrowings.active.count).to eq(1)
    end
  end
end
