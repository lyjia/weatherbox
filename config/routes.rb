Rails.application.routes.draw do
  root "dashboard#index"

  namespace :api do
    resource :settings, only: %i[show update]
    resources :weather, only: %i[index]
    resources :calendar, only: %i[index]
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
