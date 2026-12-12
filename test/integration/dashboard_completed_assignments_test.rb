require "test_helper"
require_relative "../support/marketplace_test_factory"

class DashboardCompletedAssignmentsTest < ActionDispatch::IntegrationTest
  include MarketplaceTestFactory
  self.fixture_table_names = []

  setup do
    @owner = create_marketplace_account(prefix: "history-poster")
    @lawyer = create_marketplace_account(prefix: "history-lawyer")
  end

  test "the localized dashboard links to confirmed work and its details" do
    completed_at = 2.days.ago.beginning_of_day + 30.minutes
    job = travel_to(completed_at) { finish("Confirmed hearing") }
    job.audit_events.create!(actor_user: @owner.user, action: "assignment.completed")
    sign_in_as(@lawyer.user)

    %i[nl fr de en].each do |locale|
      get dashboard_path(locale:)
      assert_select "a.summary-card--completed[href='#{completed_assignments_path(locale:)}'] strong", text: "1"

      get completed_assignments_path(locale:)
      assert_response :success
      assert_select ".completed-history a[href='#{dashboard_path(locale:)}']"
      assert_select "h1", text: I18n.t("marketplace.dashboard.completed_by_you", locale:)
      assert_select "a.completed-history__item", count: 1
      assert_select "a.completed-history__item[href='#{assignment_path(job, locale:)}']", text: /Confirmed hearing/ do
        assert_select "time[datetime='#{completed_at.to_date.iso8601}']",
          text: I18n.t("marketplace.dashboard.completed_on", locale:, date: completed_at.strftime("%d/%m/%Y"))
      end
      assert_not_includes response.body, "Translation missing"
    end

    get assignment_path(job, locale: :en)
    assert_response :success
    assert_select "h1", text: job.title
  end

  test "another lawyer at the same firm cannot request a colleague's history" do
    job = finish("Private hearing")
    colleague = create_marketplace_account(prefix: "history-colleague")
    colleague.user.memberships.create!(firm: @lawyer.firm, role: "member")
    sign_in_as(colleague.user)

    get completed_assignments_path(locale: :en), params: { user_id: @lawyer.user.id }
    assert_response :success
    assert_select ".completed-history__empty", text: I18n.t("marketplace.dashboard.no_completed_assignments", locale: :en)
    assert_select "a.completed-history__item", count: 0
    assert_not_includes response.body, job.title
  end

  test "history orders by completion then id and clamps navigation to ten items per page" do
    recent = travel_to(1.day.ago) { Array.new(10) { |i| finish("Recent job #{i}") } }
    oldest = travel_to(1.month.ago) { finish("Older job") }
    sign_in_as(@lawyer.user)

    get completed_assignments_path(locale: :fr), params: { page: -1, per_page: 100 }
    assert_response :success
    expected = recent.reverse.map { |job| assignment_path(job, locale: :fr) }
    assert_equal expected, css_select("a.completed-history__item").map { |link| link["href"] }
    assert_select ".completed-history__period strong", text: "11"
    assert_select ".completed-history nav span", text: I18n.t("notification_center.page", locale: :fr, current: 1, total: 2)
    assert_select "a[rel='next'][href='#{completed_assignments_path(locale: :fr, page: 2)}']"

    get completed_assignments_path(locale: :fr), params: { page: 10_000 }
    assert_response :success
    assert_select "a.completed-history__item", count: 1
    assert_select "a.completed-history__item[href='#{assignment_path(oldest, locale: :fr)}']"
    assert_select "a[rel='prev'][href='#{completed_assignments_path(locale: :fr, page: 1)}']"
  end

  test "history requires sign-in and lawyer verification" do
    get completed_assignments_path(locale: :en)
    assert_redirected_to new_session_path(locale: :en)

    sign_in_as(create_marketplace_account(prefix: "history-pending", verified: false).user)
    get completed_assignments_path(locale: :en)
    assert_redirected_to verification_status_path(locale: :en)
  end

  private

  def finish(title)
    job = create_assignment_for(@owner, title:)
    create_proposal_for(job, @lawyer).award!(actor: @owner.user)
    job.reload.complete!(actor: @owner.user)
  end
end
