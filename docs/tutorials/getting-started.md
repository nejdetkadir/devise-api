# Getting started

Build a JSON API where clients sign up, sign in, call a protected endpoint, refresh their tokens and sign out. About 15 minutes. You need Ruby >= 3.1 and Rails >= 7.0. (Every step below was run verbatim against a fresh Rails 8.1 `--api` app.)

## 1. Create the app and install the gems

```bash
rails new notes_api --api
cd notes_api
bundle add devise devise-api
bin/rails generate devise:install
bin/rails generate devise User
```

## 2. Add the `:api` module

```ruby
# app/models/user.rb
class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :api
end
```

`devise_for :users` (added to `config/routes.rb` by the Devise generator) now also draws the token endpoints:

```bash
bin/rails routes -g tokens
#   sign_up_user_tokens POST /users/tokens/sign_up
#   sign_in_user_tokens POST /users/tokens/sign_in
#   refresh_user_tokens POST /users/tokens/refresh
#    revoke_user_tokens POST /users/tokens/revoke
#      info_user_tokens GET  /users/tokens/info
```

## 3. Create the tokens table

```bash
bin/rails generate devise_api:install
bin/rails db:migrate
```

The defaults are production-ready: tokens are stored as SHA-256 digests, accepted only in the `Authorization` header, access tokens live 1 hour, refresh tokens 1 week, and every refresh rotates the refresh token. All settings: [configuration reference](../configuration.md).

## 4. Try the flow

```bash
bin/rails server
```

```bash
# Sign up → 201 with a token pair
curl -s -X POST localhost:3000/users/tokens/sign_up \
  -H 'Content-Type: application/json' \
  -d '{"email":"ada@example.com","password":"correct-horse-battery"}'
# {"token":"<ACCESS>","refresh_token":"<REFRESH>","expires_in":3600,"token_type":"Bearer","resource_owner":{"id":1,...}}

# Who am I?
curl -s localhost:3000/users/tokens/info -H 'Authorization: Bearer <ACCESS>'

# Refresh → a NEW access token and a NEW refresh token; the old refresh token is now revoked
curl -s -X POST localhost:3000/users/tokens/refresh -H 'Authorization: Bearer <REFRESH>'

# Sign out → 204
curl -s -X POST localhost:3000/users/tokens/revoke -H 'Authorization: Bearer <NEW_ACCESS>'
```

Presenting an already-rotated refresh token again revokes the whole session family — that is the reuse detection protecting you from stolen refresh tokens. Clients must always keep the latest refresh token (see [SPA and mobile clients](../how-to/spa-and-mobile-clients.md)).

## 5. Protect your own endpoints

```bash
bin/rails generate model Note user:references body:text
bin/rails db:migrate
```

```ruby
# app/models/user.rb
has_many :notes, dependent: :destroy
```

```ruby
# app/controllers/notes_controller.rb
class NotesController < ApplicationController
  before_action :authenticate_devise_api_token!

  def index
    render json: current_devise_api_user.notes
  end

  def create
    note = current_devise_api_user.notes.create!(body: params.require(:body))
    render json: note, status: :created
  end
end
```

```ruby
# config/routes.rb
resources :notes, only: %i[index create]
```

`authenticate_devise_api_token!` answers `401` with a JSON error (`invalid_token`, `expired_token`, `revoked_token` or `inactive_resource_owner`) unless the request carries a valid token. Prefer Devise's own `authenticate_user!` / `current_user`? Turn on `api.warden_strategy` — see [Devise helpers and authorization](../how-to/devise-helpers-and-authorization.md).

## 6. Test it

With [rspec-rails](https://github.com/rspec/rspec-rails) (`bundle add rspec-rails --group development,test && bin/rails generate rspec:install`); for Minitest, `include Devise::Api::TestHelpers` in `ActionDispatch::IntegrationTest` instead.

```ruby
# spec/rails_helper.rb
require 'devise/api/test_helpers'
RSpec.configure { |config| config.include Devise::Api::TestHelpers, type: :request }
```

```ruby
# spec/requests/notes_spec.rb
RSpec.describe 'Notes', type: :request do
  let(:user) { User.create!(email: 'ada@example.com', password: 'correct-horse-battery') }

  it 'lists my notes' do
    user.notes.create!(body: 'hello')

    get '/notes', headers: devise_api_auth_headers(user)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.first['body']).to eq 'hello'
  end

  it 'rejects anonymous requests' do
    get '/notes'

    expect(response).to have_http_status(:unauthorized)
  end
end
```

## 7. Before going to production

- Schedule `bin/rails devise_api:tokens:prune` (daily) — expired token rows are kept until pruned.
- Rate-limit the token endpoints: [rate limiting](../how-to/rate-limiting.md).
- Decide how clients store tokens: [SPA and mobile clients](../how-to/spa-and-mobile-clients.md).
- Read the [security checklist](../../README.md#security-checklist).
