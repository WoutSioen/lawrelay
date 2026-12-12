require "test_helper"
require_relative "../support/marketplace_test_factory"

class HomeControllerTest < ActionDispatch::IntegrationTest
  include MarketplaceTestFactory

  test "guests and unverified members see an access explanation instead of an empty marketplace" do
    owner = create_marketplace_account(prefix: "home-private")
    assignment = create_assignment_for(owner, title: "Not available without verification")
    pending = create_marketplace_account(prefix: "home-pending", verified: false)

    [ nil, pending.user ].each do |user|
      sign_in_as(user) if user
      %i[nl fr de en].each do |locale|
        get root_path(locale:)

        assert_response :success
        assert_select "#assignments .opportunities-access", text: I18n.t("marketing.home.opportunities.demo_caption", locale:)
        assert_select "#assignments a[href=?]", assignments_path(locale:), count: 1
        assert_select ".empty-opportunities, .opportunity-card", count: 0
        assert_not_includes response.body, assignment.title
      end
    end
  end

  test "verified members see the actual empty state when no assignments are open" do
    sign_in_as(create_marketplace_account(prefix: "home-empty").user)
    get root_path(locale: :nl)
    assert_response :success
    assert_select ".empty-opportunities h3", text: I18n.t("marketing.home.opportunities.empty_heading", locale: :nl)
    assert_select ".opportunities-access", count: 0
  end

  test "real assignment details stay hidden until the member completes two factor authentication" do
    account = create_marketplace_account(prefix: "home-mfa")
    assignment = create_assignment_for(account, title: "Private hearing behind the second factor")
    assignment.update!(urgent: true, starts_at: 1.hour.from_now, response_deadline_at: 30.minutes.from_now)
    secret = account.user.begin_two_factor_setup!(password: "password1234")
    recovery_codes = account.user.enable_two_factor!(ROTP::TOTP.new(secret, issuer: "LawRelay").now)
    sign_in_as(account.user)

    %w[nl fr de en].each do |locale|
      get root_path(locale: locale)
      assert_response :success
      assert_not_includes response.body, assignment.title
      assert_select "a.opportunity-card", count: 0
      assert_select ".opportunities-access", count: 1
      assert_select ".empty-opportunities", count: 0
    end

    post verify_two_factor_authentication_path(locale: :en), params: { recovery_code: recovery_codes.first }
    assert_redirected_to dashboard_path(locale: :en)
    get root_path(locale: :en)
    assert_response :success
    assert_includes response.body, assignment.title
  end

  test "verified members without two factor authentication retain featured assignments" do
    account = create_marketplace_account(prefix: "home-no-mfa")
    assignment = create_assignment_for(account, title: "Featured verified member assignment")
    assignment.update!(urgent: true, starts_at: 1.hour.from_now, response_deadline_at: 30.minutes.from_now)
    sign_in_as(account.user)

    get root_path(locale: :en)
    assert_response :success
    assert_includes response.body, assignment.title
  end

  test "the homepage example uses the full catalogued court and its official address" do
    names = {
      nl: "Rechtbank van eerste aanleg Antwerpen — afdeling Antwerpen",
      fr: "Tribunal de première instance Anvers — division Anvers",
      de: "Gericht erster Instanz Antwerpen — Abteilung Antwerpen",
      en: "Court of first instance Antwerp — division Antwerp"
    }
    names.each do |locale, name|
      get root_path(locale:)

      assert_response :success
      assert_select ".hero-assignment-preview .assignment-facts" do
        assert_select "div", text: "#{I18n.t('marketplace.show.court', locale:)}#{name}", count: 1
        assert_select "div", text: "#{I18n.t('marketplace.show.location', locale:)}Bolivarplaats 20 bus 1, 2000 Antwerpen", count: 1
        assert_select "dd", text: /Familierechtbank|Family Court|Familiengericht|tribunal de la famille/i, count: 0
      end
    end
  end

  test "board cards display the court separately from the full hearing address" do
    account = create_marketplace_account(prefix: "board-court-address")
    assignment = create_assignment_for(account, title: "Canonical court card")
    assignment.update!(court: "Rechtbank van eerste aanleg Antwerpen — afdeling Antwerpen", city: "Antwerpen")
    sign_in_as(account.user)

    get assignments_path(locale: :en)

    assert_response :success
    card = css_select("article.assignment-card").find { |node| node.at_css("h2 a")&.text == assignment.title }
    assert_not_nil card
    assert_select card, ".assignment-facts" do
      assert_select "div", text: "CourtCourt of first instance Antwerp — division Antwerp", count: 1
      assert_select "div", text: "LocationBolivarplaats 20 bus 1, 2000 Antwerpen", count: 1
      assert_select "dd", text: /· Antwerpen\z/, count: 0
    end
  end
end
