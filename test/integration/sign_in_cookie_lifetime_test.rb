require "test_helper"

class SignInCookieLifetimeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @credentials = { email_address: @user.email_address, password: "password" }
  end

  test "only an explicit opt-in persists a member login" do
    freeze_time do
      [ {}, { remember_me: "0" }, { remember_me: "true" } ].each do |options|
        post session_path(locale: :en), params: @credentials.merge(options)

        assert_redirected_to dashboard_path(locale: :en)
        assert_browser_cookie
        assert_equal 30.days.from_now, @user.sessions.sole.expires_at
        delete session_path(locale: :en)
      end
    end
  end

  test "a browser left open cannot exceed the server limit" do
    freeze_time do
      post session_path(locale: :en), params: @credentials
      assert_browser_cookie
      login = @user.sessions.sole

      travel_to login.expires_at
      get settings_path(locale: :en)
      assert_redirected_to new_session_path(locale: :en)
      assert_not Session.exists?(login.id)
    end
  end

  test "remembered sign-in expires in 30 days and is revoked on logout" do
    freeze_time do
      post session_path(locale: :en), params: @credentials.merge(remember_me: "1")

      assert_redirected_to dashboard_path(locale: :en)
      assert_cookie_expiry 30.days.from_now
      assert_equal 30.days.from_now, @user.sessions.sole.expires_at
      old_cookie = cookies[:session_id]

      delete session_path(locale: :en)
      assert_empty cookies[:session_id]
      assert_empty @user.sessions.reload
      cookies["session_id"] = old_cookie
      get settings_path(locale: :en)
      assert_redirected_to new_session_path(locale: :en)

      post session_path(locale: :en), params: @credentials
      assert_browser_cookie
    end
  end

  test "second factor verification keeps the original sign-in choice through rotation" do
    secret = @user.begin_two_factor_setup!(password: "password")
    codes = @user.enable_two_factor!(ROTP::TOTP.new(secret, issuer: "LawRelay").now)

    [ "1", "0" ].each_with_index do |choice, index|
      post session_path(locale: :en), params: @credentials.merge(remember_me: choice)
      assert_redirected_to challenge_two_factor_authentication_path(locale: :en)
      pending_login = @user.sessions.reload.sole
      assert_not_predicate pending_login, :two_factor_verified?

      post verify_two_factor_authentication_path(locale: :en), params: {
        recovery_code: codes[index], remember_me: choice == "1" ? "0" : "1"
      }

      assert_redirected_to dashboard_path(locale: :en)
      assert_not Session.exists?(pending_login.id)
      login = @user.sessions.reload.sole
      assert_predicate login, :two_factor_verified?
      choice == "1" ? assert_cookie_expiry(login.expires_at) : assert_browser_cookie
      delete session_path(locale: :en)
    end
  end

  test "admin sessions always retain their 15-minute limit" do
    @user.update!(system_role: "admin")
    freeze_time do
      post session_path(locale: :en), params: @credentials.merge(remember_me: "1")
      assert_redirected_to admin_users_path(locale: :en)
      assert_cookie_expiry 15.minutes.from_now
      assert_equal 15.minutes.from_now, @user.sessions.sole.expires_at
    end
  end

  private

  def session_cookie
    cookie = Array(response.headers["set-cookie"]).find { |header| header.start_with?("session_id=") }
    assert cookie
    assert_match(/;\s*httponly/i, cookie)
    assert_match(/;\s*samesite=lax/i, cookie)
    cookie
  end

  def assert_browser_cookie
    assert_no_match(/;\s*(expires|max-age)=/i, session_cookie)
  end

  def assert_cookie_expiry(time)
    assert_match(/;\s*expires=#{Regexp.escape(time.httpdate)}/i, session_cookie)
  end
end
