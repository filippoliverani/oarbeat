# frozen_string_literal: true

Rails.application.routes.draw do # rubocop:disable Metrics/BlockLength -- the one routes file, generated comments included
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get 'up' => 'rails/health#show', as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  get '/auth/github/callback', to: 'sessions#create'
  get '/auth/failure', to: 'sessions#failure'
  resource :session, only: %i[new destroy]

  namespace :webhooks do
    post :github, to: 'github#create'
    post :heroku, to: 'heroku#create'
    post :datadog, to: 'datadog#create'
    post :jira, to: 'jira#create'
    post :qlty, to: 'qlty#create'
    post :deploys, to: 'deploys#create'
  end

  namespace :settings do
    resources :provider_connections, only: %i[index edit update], param: :provider do
      member do
        post :test
        post :replay
        post :sync
        post :backfill
      end
    end
    resources :signed_in_users, only: %i[index destroy]
    resources :annotations, only: %i[index create update destroy]
    resources :jira_identities, only: %i[index update]
    resources :attribution_rules, only: %i[index create update destroy] do
      member do
        post :move
      end
    end
  end

  resource :delivery, only: :show, controller: 'dashboard'
  namespace :home do
    resource :readings, only: :show
  end
  resource :flow, only: :show, controller: 'flow'
  resource :code_health, only: :show, controller: 'code_health'
  resources :hotspots, only: :index
  resources :deployments, only: %i[index show], path: 'deploys'
  resources :pull_requests, only: :index
  resources :issues, only: :index
  resource :in_progress, only: :show, controller: 'in_progress'
  resources :code_analysis_runs, only: :index, path: 'analysis_reports'
  resources :code_smells, only: :index, path: 'smells'
  resources :people, only: :index
  get 'people/:login', to: 'people#show', as: :person, constraints: { login: %r{[^/]+} }

  # Defines the root path route ("/")
  root 'home#show'
end
