require "rails_helper"

RSpec.describe "OpenAPI document" do
  it "describes every API route, and no others" do
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      next unless path.start_with?("/api/v1")

      "#{route.verb} #{path.delete_prefix("/api/v1").sub(/:\w*serial_number/, "{serial_number}").sub(":id", "{id}")}"
    end

    paths = YAML.load_file(Rails.root.join("public/openapi.yaml")).fetch("paths")
    documented = paths.flat_map do |path, operations|
      operations.except("parameters").keys.map { |verb| "#{verb.upcase} #{path}" }
    end

    expect(documented).to match_array(routes)
  end
end
