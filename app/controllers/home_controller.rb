class HomeController < ApplicationController
  allow_unauthenticated_access

  def index
    @can_view_assignments = authenticated? && current_user.marketplace_verified? &&
      (!current_user.two_factor_enabled? || Current.session.two_factor_verified?)
    return unless @can_view_assignments

    @featured_assignments = Assignment.accepting_proposals.ordered.includes(:proposals).limit(3)
  end
end
