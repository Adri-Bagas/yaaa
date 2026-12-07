module Helpers
  # Static helper for case-insensitive search filtering and list pagination.
  module Searchable
    DEFAULT_LIMIT = 200

    module_function

    def apply(dataset, raw_query, columns, limit: DEFAULT_LIMIT, offset: nil)
      query = raw_query.to_s.strip
      scoped = dataset

      if !query.empty? && !columns.empty?
        pattern = "%#{dataset.escape_like(query)}%"
        condition = columns.map { |col| Sequel.ilike(col, pattern) }.reduce(:|)
        scoped = scoped.where(condition)
      end

      scoped = scoped.limit(limit) if limit
      scoped = scoped.offset(offset) if offset
      scoped
    end
  end
end