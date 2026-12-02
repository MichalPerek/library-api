require "rails_helper"

RSpec.describe "Readers API", type: :request do
  let(:attributes) { { card_number: "000007", name: "Ada Lovelace", email: "ada@example.com" } }

  it "registers a reader" do
    post "/api/v1/readers", params: attributes, as: :json

    expect(response).to have_http_status(:created)
    expect(json).to eq(attributes.stringify_keys)
  end

  it "reports a taken card number and email as validation errors" do
    create(:reader, card_number: "000007", email: "ada@example.com")

    post "/api/v1/readers", params: attributes, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "details").keys).to contain_exactly("card_number", "email")
  end

  it "lists readers by card number" do
    create(:reader, card_number: "000002")
    create(:reader, card_number: "000001")

    get "/api/v1/readers"

    expect(json["readers"].pluck("card_number")).to eq(%w[ 000001 000002 ])
  end
end
