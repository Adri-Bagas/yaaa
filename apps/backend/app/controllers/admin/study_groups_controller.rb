module Admin
  # Kelas of an academic year, with their wali kelas and enrolled students
  class StudyGroupsController < BaseController
    def index
      year_id = request.params['academic_year_id'].to_s.empty? ? AcademicYear.active&.id : request.params['academic_year_id'].to_i
      groups = StudyGroup.live.where(academic_year_id: year_id).eager(:homeroom_teacher).order(:grade_level, :name).all
      counts = StudentEnrollment.active.where(study_group_id: groups.map(&:id)).group_and_count(:study_group_id)
                                .to_hash(:study_group_id, :count)
      json_response(groups.map { |g| render(g).merge(students: counts.fetch(g.id, 0)) })
    end

    def create
      year = body['academic_year_id'] ? AcademicYear[body['academic_year_id'].to_i] : AcademicYear.active
      return halt_error(422, 'Buat dan aktifkan tahun ajaran dulu') unless year

      group = StudyGroup.new(academic_year_id: year.id)
      assign(group) || save(group) { |g| json_response(render(g).merge(students: 0), status: 201) }
    end

    def update
      group = StudyGroup.live.first(id: params[:id])
      return halt_error(404, 'Kelas tidak ditemukan') unless group

      assign(group) || save(group) { |g| json_response(render(g.refresh)) }
    end

    # GET /api/admin/study-groups/:id/students
    def students
      group = StudyGroup.live.first(id: params[:id])
      return halt_error(404, 'Kelas tidak ditemukan') unless group

      enrollments = StudentEnrollment.active.where(study_group_id: group.id).eager(:student).all
                                     .sort_by { |e| e.student.name }
      json_response(enrollments.map do |e|
        { enrollment_id: e.id, id: e.student.id, name: e.student.name, nis: e.student.local_student_id }
      end)
    end

    action :index, :create, :update, :students

    private

    # Returns an error response, or nil when the fields are valid
    def assign(group)
      name = text('name')
      grade = body['grade_level'].to_i
      return halt_error(422, 'Nama kelas wajib diisi') if name.empty?
      return halt_error(422, 'Tingkat harus 1 sampai 12') unless (1..12).cover?(grade)

      homeroom = body['homeroom_teacher_id'].to_s.empty? ? nil : body['homeroom_teacher_id'].to_i
      return halt_error(422, 'Guru tidak ditemukan') if homeroom && !Teacher.first(id: homeroom, deleted_at: nil)

      group.set(name: name, grade_level: grade, homeroom_teacher_id: homeroom)
      nil
    end

    def render(group)
      { id: group.id, name: group.name, grade_level: group.grade_level, academic_year_id: group.academic_year_id,
        homeroom_teacher_id: group.homeroom_teacher_id, homeroom_teacher: group.homeroom_teacher&.name }
    end
  end
end
