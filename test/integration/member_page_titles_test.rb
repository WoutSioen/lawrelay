require "test_helper"
require_relative "../support/marketplace_test_factory"

class MemberPageTitlesTest < ActionDispatch::IntegrationTest
  include MarketplaceTestFactory

  test "member tabs have localized titles without assignment content" do
    account = create_marketplace_account(prefix: "tab-title")
    assignment = create_assignment_for(account, title: "Private hearing information")
    sign_in_as(account.user)

    %i[nl fr de en].each do |locale|
      {
        dashboard_path(locale:) => "marketplace.dashboard.title",
        assignments_path(locale:) => "marketplace.index.title",
        new_assignment_path(locale:) => "marketplace.new.title",
        assignment_path(assignment, locale:) => "marketplace.form.details_legend"
      }.each do |path, key|
        get path
        assert_response :success
        assert_select "head title", text: "#{I18n.t(key, locale:)} — LawRelay", count: 1
      end
    end
  end
end
