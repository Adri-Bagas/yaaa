module Subjects
  class IndexService < Service
    private

    def perform
      success(SubjectSerializer.render_as_hash(Subject.active.order(:grade_level, :name).all))
    end
  end
end
