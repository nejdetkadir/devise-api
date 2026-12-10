# Two-factor authentication

devise-api does not implement OTP itself; it gives you one hook that runs right before any token is issued — `api.authorize_token_issuance` — and you plug your second factor into it. The example uses [devise-two-factor](https://github.com/devise-two-factor/devise-two-factor) (`otp_required_for_login`, `validate_and_consume_otp!`), but any OTP/WebAuthn library works the same way.

```ruby
# config/initializers/devise.rb
config.api.configure do |api|
  api.authorize_token_issuance = lambda { |user, action, request|
    # Refreshes continue an already-verified session; sign up has no second factor yet
    next true unless action == :sign_in && user.otp_required_for_login?

    code = request.params[:otp_attempt]
    next :otp_required if code.blank?

    user.validate_and_consume_otp!(code) ? true : :invalid_otp
  }
end
```

```yaml
# config/locales/en.yml
en:
  devise:
    api:
      error_response:
        otp_required: "Enter the code from your authenticator app"
        invalid_otp: "The code is not valid"
```

The client flow:

1. `POST /users/tokens/sign_in` with email + password → `401 {"error": "otp_required", ...}` for users with 2FA (password already verified; no token issued).
2. Ask for the code, repeat the request with `"otp_attempt": "123456"` → `200` with tokens, or `401 invalid_otp`.

Notes:

- The hook runs **after** the password check, so `otp_required` never reveals whether a password was right for an unknown account.
- Return values: `true` issues; `false`/`nil` → `token_issuance_denied`; a Symbol → that error code (HTTP 401). The `action` is `:sign_in`, `:sign_up`, `:refresh` or `:password_reset`.
- Decide what a password reset means for 2FA users: the JSON reset endpoint consults the hook with `:password_reset` before returning tokens (refuse there to make them sign in with their second factor).
- Personal access tokens are created by your own code (`create_devise_api_personal_token!`), so require recent 2FA in that controller action.
- Rate-limit the sign-in endpoint so codes cannot be brute-forced: [rate limiting](rate-limiting.md).
