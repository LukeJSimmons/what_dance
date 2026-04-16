Rails.application.routes.draw do
  devise_for :users

  root "songs#index"

  resources :songs, only: [:index, :show] do
    collection do
      get :search
      get :lookup
    end
    member do
      post :reanalyze
      patch :correct_time_signature
    end
  end

  resources :dances, only: [:index, :show]

  get "up" => "rails/health#show", as: :rails_health_check
end
