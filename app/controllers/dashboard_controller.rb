class DashboardController < ApplicationController
  ITEMS_PER_PAGE = 10

  before_action :require_verified_lawyer

  def index
    @assignments = current_firm.assignments.includes(:proposals).order(created_at: :desc)
    @open_assignments = @assignments.open
    accepted_assignment_ids = current_user.proposals.where(status: "accepted").select(:assignment_id)
    related_assignments = Assignment.where(firm_id: current_firm.id).or(Assignment.where(id: accepted_assignment_ids))
    @next_assignment_at = related_assignments.where(kind: Assignment::KINDS.fetch(:court_replacement))
      .active.upcoming.minimum(:starts_at)
    @proposal_count = current_user.proposals.count
    @completed_assignment_count = Proposal.completed_assignment_counts([ current_user.id ]).fetch(current_user.id, 0)
    @proposal_total_pages = [ @proposal_count.ceildiv(ITEMS_PER_PAGE), 1 ].max
    @proposal_page = (Integer(params[:proposal_page], exception: false) || 1).clamp(1, @proposal_total_pages)
    @recent_proposals = current_user.proposals.includes(:assignment).order(created_at: :desc, id: :desc)
      .offset((@proposal_page - 1) * ITEMS_PER_PAGE).limit(ITEMS_PER_PAGE)
    @notifications = current_user.notifications.unread.includes(:subject).order(created_at: :desc).limit(5)
    @suggested_assignments = Matching::AssignmentSuggestions.new(user: current_user).call
  end

  def completed_assignments
    completed = Assignment.where(id: current_user.proposals.confirmed_completions.select(:assignment_id))
    @completed_assignment_count = completed.count
    @total_pages = [ @completed_assignment_count.ceildiv(ITEMS_PER_PAGE), 1 ].max
    @page = (Integer(params[:page], exception: false) || 1).clamp(1, @total_pages)
    @completed_assignments = completed.order(closed_at: :desc, id: :desc)
      .offset((@page - 1) * ITEMS_PER_PAGE).limit(ITEMS_PER_PAGE)
  end
end
