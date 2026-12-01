require "rails_helper"

RSpec.describe "Readers API", type: :request do
  let(:attributes) { { card_number: "000007", name: "Ada Lovelace", email: "ada@example.com" } }

  it "registers a reader" do
    post "/api/v1/readers", params: attributes, as: :json

    expect(response).to have_http_status(:created)
    expect(json).to eq(attributes.stringify_keys)
  end

  it "returns validation errors for a taken card number and email" do
    create(:reader, card_number: "000007", email: "ada@example.com")

    post "/api/v1/readers", params: attributes, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "details").keys).to contain_exactly("card_number", "email")
  end

  { card_number: { email: "other@example.com" }, email: { card_number: "000008" } }.each do |field, other_values|
    it "reports a taken #{field} the same way when it is saved after validation" do
      create(:reader, attributes.merge(other_values))
      reader = Reader.new(attributes)
      allow(Reader).to receive(:new).and_return(reader)
      # Skipping validation stands for having passed it before the other save.
      allow(reader).to receive(:save!).and_wrap_original { |save| save.call(validate: false) }

      post "/api/v1/readers", params: attributes, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to eq(field.to_s => [ "has already been taken" ])
    end
  end

  it "lists readers" do
    create(:reader, card_number: "000002")
    create(:reader, card_number: "000001")

    get "/api/v1/readers"

    expect(json["readers"].pluck("card_number")).to eq(%w[ 000001 000002 ])
  end
end
