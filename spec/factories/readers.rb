FactoryBot.define do
  factory :reader do
    sequence(:card_number) { |n| format("%06d", n) }
    name { "Ada Lovelace" }
    sequence(:email) { |n| "reader#{n}@example.com" }
  end
end
