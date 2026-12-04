module Admin
  class SubjectService < TimetableService
    private

    def resource
      'subject'
    end

    def dataset
      Subject.active
    end

    def save(record)
      name = @body['name']
      return failure('subject_name_required', status: 422) unless name.is_a?(String)

      name = name.strip
      grade = integer(@body['grade_level'])
      return failure('subject_name_required', status: 422) if name.empty?
      return failure('invalid_grade_level', status: 422) unless (1..12).cover?(grade)

      duplicates = dataset.where(name: name, grade_level: grade)
      duplicates = duplicates.exclude(id: record.id) if record
      return failure('subject_already_exists', status: 409) unless duplicates.empty?

      attrs = { name: name, grade_level: grade }
      record ||= Subject.new
      record.set(attrs).save
      saved(SubjectSerializer.render_as_hash(record))
    end

    def destroy(record)
      if Schedule.active.where(subject_id: record.id).any?
        return failure('subject_in_use', status: 409)
      end

      soft_delete(record)
    end
  end
end
