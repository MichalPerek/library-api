Rswag::Ui.configure do |config|
  config.openapi_endpoint "/openapi.yaml", "Library API"
  # Otherwise the page may send the document's address to validator.swagger.io.
  config.config_object[:validatorUrl] = nil
end
