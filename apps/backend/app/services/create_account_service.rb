# TU creates a login for a student, a teacher or a staff member, with the matching profile row and role.
class CreateAccountService
  KINDS = %w[student teacher admin].freeze
  MIN_PASSWORD = 8
  EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

  def self.call(params)
    new(params).call
  end

  def initialize(params)
    @params = params.transform_values { |v| v.is_a?(String) ? v.strip : v }
  end

  def call
    kind = @params['kind']
    return fail('Pilih jenis akun') unless KINDS.include?(kind)

    name = @params['name'].to_s
    email = @params['email'].to_s.downcase
    password = @params['password'].to_s
    return fail('Nama wajib diisi') if name.empty?
    return fail('Email tidak valid') unless EMAIL.match?(email)
    return fail("Kata sandi minimal #{MIN_PASSWORD} karakter") if password.length < MIN_PASSWORD

    profile_error = profile_errors(kind)
    return fail(profile_error) if profile_error

    user = DB.transaction do
      user = User.create(name: name, email: email, password: password)
      DB[:user_roles].insert(user_id: user.id, role_id: Role.named(kind).id)
      create_profile(kind, user, name)
      user
    end
    ServiceResult.ok(user)
  rescue Sequel::UniqueConstraintViolation => e
    fail(duplicate_message(e))
  rescue Sequel::ValidationFailed => e
    fail(e.model ? e.model.errors.full_messages.join(', ') : e.message)
  end

  private

  def profile_errors(kind)
    case kind
    when 'student'
      return 'NIS wajib diisi' if @params['local_student_id'].to_s.empty?
      return 'NISN wajib diisi' if @params['national_student_id'].to_s.empty?
      return 'Angkatan wajib diisi' if @params['cohort_year'].to_s.empty?
    when 'teacher', 'admin'
      return 'Nomor pegawai wajib diisi' if @params['employee_number'].to_s.empty?
    end
    nil
  end

  def create_profile(kind, user, name)
    case kind
    when 'student'
      student = Student.create(user_id: user.id, name: name, local_student_id: @params['local_student_id'],
                               national_student_id: @params['national_student_id'], cohort_year: @params['cohort_year'])
      enroll(student)
    when 'teacher'
      Teacher.create(user_id: user.id, name: name, employee_number: @params['employee_number'],
                     work_email: user.email)
    when 'admin'
      Staff.create(user_id: user.id, name: name, employee_number: @params['employee_number'])
    end
  end

  # Optional: put a new student straight into a kelas
  def enroll(student)
    return if @params['study_group_id'].to_s.empty?

    group = StudyGroup.live.first(id: @params['study_group_id'].to_i)
    raise Sequel::ValidationFailed, 'Kelas tidak ditemukan' unless group

    StudentEnrollment.create(student_id: student.id, study_group_id: group.id,
                             academic_year_id: group.academic_year_id, status: 'active')
  end

  def duplicate_message(error)
    text = error.message
    return 'Email sudah dipakai akun lain' if text.include?('email')
    return 'NIS sudah dipakai siswa lain' if text.include?('local_student_id')
    return 'NISN sudah dipakai siswa lain' if text.include?('national_student_id')
    return 'Nomor pegawai sudah dipakai' if text.include?('employee_number')

    'Data ini sudah ada'
  end

  def fail(message) = ServiceResult.fail(:invalid, message)
end
