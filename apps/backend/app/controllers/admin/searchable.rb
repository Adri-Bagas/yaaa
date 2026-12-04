module Admin
  # Shared case-insensitive search filtering for admin list controllers.
  module Searchable
    private

    def search_query
      raw = params.key?('q') ? params['q'] : (params[:q] || request.params['q'])
      raw.to_s.strip
    end

    def apply_search(dataset, query, columns)
      return dataset if query.empty? || columns.empty?

      pattern = "%#{dataset.escape_like(query)}%"
      condition = columns.map { |col| Sequel.ilike(col, pattern) }.reduce(:|)
      dataset.where(condition)
    end
  end
end
