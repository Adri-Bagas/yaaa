module Admin
  # Controller for listing teachers in the admin panel.
  class TeachersController < Controller
    include Searchable

    SEARCH_COLUMNS = %i[name employee_number].freeze
    LIST_LIMIT = 200

    # GET /api/admin/teachers
    def index
      authorize!('admin')

      dataset = apply_search(Teacher.active, search_query, SEARCH_COLUMNS)
      teachers = dataset.eager(:user).order(:name).limit(LIST_LIMIT).all
      return json_response([]) if teachers.empty?

      teacher_ids = teachers.map(&:id)
      lesson_counts = Schedule.active
                              .where(teacher_id: teacher_ids)
                              .group_and_count(:teacher_id)
                              .naked
                              .as_hash(:teacher_id, :count)

      homeroom_names = StudyGroup.active
                                 .where(homeroom_teacher_id: teacher_ids)
                                 .order(:name)
                                 .naked
                                 .select(:homeroom_teacher_id, :name)
                                 .all
                                 .each_with_object(Hash.new { |h, k| h[k] = [] }) do |row, map|
                                   map[row[:homeroom_teacher_id]] << row[:name]
                                 end

      json_response(
        Admin::TeacherSerializer.render_as_hash(
          teachers,
          lesson_counts: lesson_counts,
          homeroom_names_by_teacher_id: homeroom_names
        )
      )
    end
  end
end
