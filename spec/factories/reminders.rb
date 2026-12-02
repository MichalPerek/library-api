FactoryBot.define do
  factory :reminder do
    borrowing
    kind { "due_soon" }
    scheduled_at { Time.current }
  end
end
