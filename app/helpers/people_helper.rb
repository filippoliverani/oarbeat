# frozen_string_literal: true

module PeopleHelper
  def person_link(login)
    return login if !sees_person?(login) || Contributor.excluded?(login)

    link_to login, person_path(login, @filters&.to_query || {}), class: 'text-accent underline underline-offset-2' # rubocop:disable Rails/HelperInstanceVariable -- carries the page's range; views without filters have none
  end

  def team_median_per_person(median)
    return unless median

    "Team median: #{number_with_precision(median, precision: 1, strip_insignificant_zeros: true)} per person"
  end
end
