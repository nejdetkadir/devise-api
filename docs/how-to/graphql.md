# GraphQL

With [graphql-ruby](https://graphql-ruby.org), authenticate in the controller and hand the user to the schema through `context`.

```ruby
# app/controllers/graphql_controller.rb
class GraphqlController < ApplicationController
  # Optional authentication: anonymous queries are allowed, resolvers decide
  def execute
    result = MyAppSchema.execute(
      params[:query],
      variables: params[:variables],
      operation_name: params[:operationName],
      context: { current_user: current_devise_api_user, current_token: current_devise_api_token }
    )
    render json: result
  end
end
```

`current_devise_api_user` is `nil` for missing, unknown, expired or revoked tokens — it only looks the token up. If you rely on it without calling `authenticate_devise_api_token!`, also reject expired/revoked tokens and inactive owners yourself, or require authentication for the whole endpoint:

```ruby
before_action :authenticate_devise_api_token!   # every query needs a valid token
```

With `api.warden_strategy = true`, `current_user` works too (`context: { current_user: current_user }`), and `current_user` returns `nil` instead of raising for anonymous requests.

In resolvers and mutations:

```ruby
class Mutations::CreateNote < Mutations::BaseMutation
  argument :body, String

  def resolve(body:)
    user = context[:current_user] or raise GraphQL::ExecutionError, 'Sign in required'
    { note: user.notes.create!(body: body) }
  end
end
```

Sign in, sign up and refresh stay on the REST token endpoints — clients call those first and send the access token with every GraphQL request.
