Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  mount Rswag::Ui::Engine => "/api-docs"
  mount MissionControl::Jobs::Engine, at: "/jobs"

  namespace :api do
    namespace :v1 do
      resources :books, only: %i[ index show create destroy ], param: :serial_number do
        resources :borrowings, only: :create
        # PATCH only: a return is a partial change, and PUT would pretend to replace the borrowing.
        patch "borrowings/:id", to: "borrowings#update"
        get "borrowings/:id/reminders", to: "reminders#index"
      end
      resources :readers, only: %i[ index create ]
    end
  end
end
