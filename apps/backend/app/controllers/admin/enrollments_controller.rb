module Admin
  # Puts a student in a kelas. A student has one enrollment per academic year, so enrolling again moves them.
  class EnrollmentsController < BaseController
    def create
      group = StudyGroup.live.first(id: body['study_group_id'].to_i)
      student = Student.first(id: body['student_id'].to_i, deleted_at: nil)
      return halt_error(404, 'Kelas atau siswa tidak ditemukan') unless group && student

      enrollment = StudentEnrollment.first(student_id: student.id, academic_year_id: group.academic_year_id)
      if enrollment
        enrollment.update(study_group_id: group.id, status: 'active', deleted_at: nil)
      else
        enrollment = StudentEnrollment.create(student_id: student.id, study_group_id: group.id,
                                              academic_year_id: group.academic_year_id, status: 'active')
      end
      json_response({ enrollment_id: enrollment.id, id: student.id, name: student.name, nis: student.local_student_id,
                      study_group_id: group.id }, status: 201)
    end

    def destroy
      soft_delete(StudentEnrollment)
    end

    action :create, :destroy
  end
end
