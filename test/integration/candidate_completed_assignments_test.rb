require "test_helper"
require_relative "../support/marketplace_test_factory"

class CandidateCompletedAssignmentsTest < ActionDispatch::IntegrationTest
  include MarketplaceTestFactory

  setup do
    @owner = create_marketplace_account(prefix: "poster")
    @candidate = create_marketplace_account(prefix: "candidate")
    @peer = create_marketplace_account(prefix: "peer")
    @listing = create_assignment_for(@owner)
    create_proposal_for(@listing, @candidate)
  end

  test "only the accepted lawyer gets credit when the poster completes an assignment" do
    job = create_assignment_for(@owner)
    selected = create_proposal_for(job, @candidate)
    other = create_proposal_for(job, @peer)
    selected.award!(actor: @owner.user)
    assert_equal "declined", other.reload.status
    assert_empty counts

    sign_in_as(@owner.user)
    patch complete_assignment_path(job, locale: :en)
    assert_equal "completed", job.reload.status
    assert_equal({ @candidate.user.id => 1 }, counts)
    assert_empty Proposal.completed_assignment_counts([ @peer.user.id, nil ])

    # Duplicate evidence for the same work cannot increase the count.
    job.audit_events.create!(actor_user: @owner.user, action: "assignment.completed")
    assert_equal({ @candidate.user.id => 1 }, counts)
  end

  test "the rolling window uses the completion time and excludes future work" do
    at = Time.zone.local(2026, 3, 31, 14)
    travel_to(at - 12.months - 1.second) { finish(@candidate) }
    travel_to(at - 12.months) { finish(@candidate) }
    travel_to(at) { finish(@candidate) }
    travel_to(at + 1.second) { finish(@peer) }

    assert_equal({ @candidate.user.id => 2 }, Proposal.completed_assignment_counts(ids, at:))
    assert_equal({ @candidate.user.id => 1, @peer.user.id => 1 },
      Proposal.completed_assignment_counts(ids, at: at + 1.second))
  end

  test "cancelled work, withdrawals and closures by someone other than the poster do not count" do
    job = create_assignment_for(@owner)
    create_proposal_for(job, @candidate).award!(actor: @owner.user)
    job.reload.cancel!(actor: @owner.user)

    job = create_assignment_for(@owner)
    create_proposal_for(job, @candidate).withdraw!(actor: @candidate.user)
    create_proposal_for(job, @peer).award!(actor: @owner.user)
    job.reload.complete!(actor: @owner.user)

    admin = create_marketplace_account(prefix: "delegate")
    admin.user.memberships.create!(firm: @owner.firm, role: "admin")
    delegated = create_assignment_for(@owner)
    create_proposal_for(delegated, @candidate).award!(actor: @owner.user)
    delegated.reload.complete!(actor: admin.user)
    assert_equal({ @peer.user.id => 1 }, counts)
  end

  test "counts appear per candidate with localized plurals and without details of other work" do
    create_proposal_for(@listing, @peer)
    @candidate.profile.update!(bar_admission_year: 2015)
    2.times { finish(@candidate) }
    finish(@peer)
    sign_in_as(@owner.user)

    %i[nl fr de en].each do |locale|
      get assignment_path(@listing, locale:)
      assert_response :success
      assert_select ".candidate-profile__completed", count: 2
      [ [ @candidate, 2 ], [ @peer, 1 ] ].each do |account, count|
        card = css_select(".candidate-proposal").find { |node| node.at_css("header strong").text == account.user.full_name }
        assert_select card, ".candidate-profile__completed strong", text: I18n.t("proposal_details.completed", locale:, count:)
        assert_select card, ".candidate-profile__completed small", text: I18n.t("proposal_details.completion_period", locale:)
        assert_select card, ".candidate-profile__note", count: account == @candidate ? 1 : 0
      end
      assert_not_includes response.body, "Confidential previous work"
      assert_not_includes response.body, "Translation missing"
    end
  end

  test "a lawyer sees their own count but not a competitor's, and zero and suspended profiles stay hidden" do
    finish(@candidate)
    sign_in_as(@candidate.user)
    get assignment_path(@listing, locale: :nl)
    assert_select ".candidate-proposal--own .candidate-profile__completed strong", text: "1 opdracht uitgevoerd via LawRelay"

    sign_in_as(@peer.user)
    get assignment_path(@listing, locale: :nl)
    assert_select ".candidate-profile__completed", count: 0
    @peer.profile.update!(bar_admission_year: 2020)
    create_proposal_for(@listing, @peer)
    get assignment_path(@listing, locale: :nl)
    assert_select ".candidate-profile dd", text: "2020"
    assert_select ".candidate-profile__completed", count: 0

    @candidate.user.update!(suspended_at: Time.current)
    sign_in_as(@owner.user)
    get assignment_path(@listing, locale: :nl)
    assert_select ".candidate-profile__completed", count: 0
    assert_select ".candidate-profile dd", text: "2020"
  end

  private

  def finish(candidate)
    job = create_assignment_for(@owner, title: "Confidential previous work")
    create_proposal_for(job, candidate).award!(actor: @owner.user)
    job.reload.complete!(actor: @owner.user)
  end

  def ids
    [ @candidate.user.id, @peer.user.id, @owner.user.id ]
  end

  def counts
    Proposal.completed_assignment_counts(ids)
  end
end
