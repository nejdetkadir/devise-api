# Action Cable

Browsers cannot set an `Authorization` header on a WebSocket handshake, so clients usually pass the access token as a query parameter of the cable URL and the connection verifies it once, when it opens.

```ruby
# app/channels/application_cable/connection.rb
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private

    def find_verified_user
      token_model = Devise.api.config.base_token_model.constantize
      token = token_model.find_by_access_token(request.params[:token])
      owner = token&.resource_owner

      reject_unauthorized_connection unless token&.active? && owner.is_a?(User) && owner.active_for_authentication?
      owner
    end
  end
end
```

```js
// client
import { createConsumer } from '@rails/actioncable'
const consumer = createConsumer(`wss://api.example.com/cable?token=${encodeURIComponent(accessToken)}`)
```

Check all of these, as the controller helpers do: the token exists (`find_by_access_token` digests the raw value), is not expired or revoked (`active?`), belongs to the expected model, and its owner is active.

Caveats:

- The token is in the cable URL, so keep it out of access logs (filter `/cable?token=` at your proxy) and prefer short access-token lifetimes.
- A connection is authenticated only when it opens. Revoking or expiring the token later does not close an open socket; disconnect explicitly when you revoke, e.g. `ActionCable.server.remote_connections.where(current_user: user).disconnect` from an `after_successful_revoke` callback.
