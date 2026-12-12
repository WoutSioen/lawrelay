require "application_system_test_case"

class MemberSignInControlsTest < ApplicationSystemTestCase
  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    Capybara.reset_sessions!
  end

  test "password reveal and persistence are independent choices on small screens in every language" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 640, deviceScaleFactor: 1, mobile: true)
    %i[nl fr de en].each do |locale|
      visit new_session_path(locale:)
      show = I18n.t("auth.sessions.show_password", locale:)
      hide = I18n.t("auth.sessions.hide_password", locale:)
      assert_selector "#password[type='password'][autocomplete='current-password']"
      assert_unchecked_field "remember_me"
      fill_in "password", with: "synthetic-only"
      find("button[aria-label='#{show}'][type='button']").click
      assert_field "password", type: "text", with: "synthetic-only"
      check "remember_me"
      find("button[aria-label='#{hide}']").send_keys(:space)
      assert_selector "#password[type='password']"
      assert_equal "synthetic-only", find("#password").value
      assert_checked_field "remember_me"
      assert_current_path new_session_path(locale:)
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    end
  end
end
