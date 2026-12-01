Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  mount Rswag::Ui::Engine => "/api-docs"

  namespace :api do
    namespace :v1 do
      resources :books, only: %i[ index show create destroy ], param: :serial_number do
        resource :borrowing, only: :create
        resource :return, only: :create
      end
      resources :readers, only: %i[ index create ]
    end
  end
end
