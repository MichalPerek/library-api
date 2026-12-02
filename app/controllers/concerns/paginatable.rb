# Page-based pagination: `?page=2&per_page=50`. A page past the end is empty, not an error.
module Paginatable
  DEFAULT_PER_PAGE = 100
  MAX_PER_PAGE = 500

  private

  # Returns the records of the requested page and the numbers to show with them.
  def paginate(relation)
    page = positive_integer_param(:page, default: 1)
    per_page = [ positive_integer_param(:per_page, default: DEFAULT_PER_PAGE), MAX_PER_PAGE ].min
    total = relation.count

    [ relation.limit(per_page).offset((page - 1) * per_page),
      { page: page, per_page: per_page, total: total, total_pages: (total / per_page.to_f).ceil } ]
  end

  def positive_integer_param(name, default:)
    value = params[name]
    return default if value.nil?
    # Digits only, and short enough that the offset stays a normal integer.
    raise ActionController::ParameterMissing, name unless value.is_a?(String) && value.match?(/\A[0-9]{1,9}\z/) && value.to_i.positive?

    value.to_i
  end
end
