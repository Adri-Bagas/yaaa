require 'time'

# Seeds one small school so the app has data to show.
class SchoolSeeder < BaseSeeder
  ACADEMIC_YEAR = '2026/2027'.freeze
  VENUE_NAME = 'Gedung Utama'.freeze
  PASSWORD = 'password123'.freeze

  STUDENTS = [
    { name: 'Ayu Lestari', national_student_id: '0071234561', local_student_id: '26001', email: 'siswa@example.com' },
    { name: 'Bagas Pratama', national_student_id: '0071234562', local_student_id: '26002', email: 'bagas@example.com' },
    { name: 'Citra Dewi', national_student_id: '0071234563', local_student_id: '26003', email: 'citra@example.com' },
    { name: 'Dimas Saputra', national_student_id: '0071234564', local_student_id: '26004', email: 'dimas@example.com' },
    { name: 'Eka Putri', national_student_id: '0071234565', local_student_id: '26005', email: 'eka@example.com' }
  ].freeze

  def seed
    year = ensure_academic_year
    venue = ensure_venue
    room = ensure_room('7A', venue, longitude: 106.8272, latitude: -6.1754, radius: 50)
    lab = ensure_room('Lab IPA', venue, radius: 50)
    math = ensure_subject('Matematika', 7)
    bahasa = ensure_subject('Bahasa Indonesia', 7)
    ipa = ensure_subject('IPA', 7)
    budi = ensure_teacher('Budi Santoso', 'T001')
    siti = ensure_teacher('Siti Aminah', 'T002')
    rina = ensure_staff('Rina Wijaya', 'S001')
    group = ensure_group('7A', 7, year, siti)
    students = ensure_students(group, year)

    ensure_schedules(group, room, lab, math, bahasa, ipa, budi, siti)
    ensure_account('guru@example.com', 'Budi Santoso', 'teacher', budi)
    ensure_account('wali@example.com', 'Siti Aminah', 'teacher', siti)
    ensure_account('staff@example.com', 'Rina Wijaya', 'staff', rina)
    students.zip(STUDENTS).each do |student, attrs|
      ensure_account(attrs[:email], attrs[:name], 'student', student)
    end
  end

  private

  def ensure_academic_year
    year = AcademicYear.where(year: ACADEMIC_YEAR).first
    year ||= AcademicYear.create(year: ACADEMIC_YEAR, is_active: true)
    AcademicYear.exclude(id: year.id).update(is_active: false)
    year.update(is_active: true) unless year.is_active
    year
  end

  def ensure_venue
    Venue.where(name: VENUE_NAME).first || Venue.create(
      name: VENUE_NAME,
      location: point(106.8272, -6.1754),
      radius: 100
    )
  end

  def ensure_room(name, venue, radius:, longitude: nil, latitude: nil)
    room = Room.where(name: name, venue_id: venue.id).first
    return room if room

    attributes = { name: name, venue_id: venue.id, radius: radius }
    attributes[:location] = point(longitude, latitude) if longitude && latitude
    Room.create(attributes)
  end

  def ensure_subject(name, grade_level)
    Subject.where(name: name, grade_level: grade_level).first ||
      Subject.create(name: name, grade_level: grade_level)
  end

  def ensure_teacher(name, employee_number)
    Teacher.where(employee_number: employee_number).first ||
      Teacher.create(name: name, employee_number: employee_number)
  end

  def ensure_staff(name, employee_number)
    Staff.where(employee_number: employee_number).first ||
      Staff.create(name: name, employee_number: employee_number)
  end

  def ensure_group(name, grade_level, academic_year, homeroom_teacher)
    group = StudyGroup.where(name: name, academic_year_id: academic_year.id).first
    if group
      group.update(grade_level: grade_level, homeroom_teacher_id: homeroom_teacher.id)
      group
    else
      StudyGroup.create(
        name: name,
        grade_level: grade_level,
        academic_year_id: academic_year.id,
        homeroom_teacher_id: homeroom_teacher.id
      )
    end
  end

  def ensure_students(group, academic_year)
    STUDENTS.map do |attributes|
      student_attrs = attributes.reject { |k, _| k == :email }
      student = Student.where(national_student_id: attributes[:national_student_id]).first
      student ||= Student.create(student_attrs.merge(cohort_year: academic_year.year[0, 4]))

      enrollment = StudentEnrollment.where(
        student_id: student.id,
        academic_year_id: academic_year.id
      ).first

      if enrollment
        enrollment.update(study_group_id: group.id, status: 'active')
      else
        StudentEnrollment.create(
          student_id: student.id,
          study_group_id: group.id,
          academic_year_id: academic_year.id,
          status: 'active'
        )
      end

      student
    end
  end

  def ensure_schedules(group, room, lab, math, bahasa, ipa, budi, siti)
    lessons = [
      [1, '07:00', '07:40', math, budi, room],
      [1, '07:40', '08:20', bahasa, siti, room],
      [2, '07:00', '07:40', ipa, siti, lab],
      [2, '07:40', '08:20', math, budi, room],
      [3, '07:00', '07:40', bahasa, siti, room],
      [3, '07:40', '08:20', ipa, siti, lab],
      [4, '07:00', '07:40', math, budi, room],
      [4, '07:40', '08:20', bahasa, siti, room],
      [5, '07:00', '07:40', ipa, siti, lab],
      [5, '07:40', '08:20', math, budi, room]
    ]

    lessons.each do |day, start_time, end_time, subject, teacher, lesson_room|
      start_at = Time.parse(start_time)
      next if Schedule.where(
        study_group_id: group.id,
        day_of_week: day,
        start_time: start_at
      ).any?

      Schedule.create(
        study_group_id: group.id,
        room_id: lesson_room.id,
        subject_id: subject.id,
        teacher_id: teacher.id,
        day_of_week: day,
        start_time: start_at,
        end_time: Time.parse(end_time)
      )
    end
  end

  def ensure_account(email, name, role_name, profile)
    user = User.where(email: email).first
    unless user
      user = User.new(
        name: name,
        email: email,
        is_active: true,
        email_verified_at: Time.now.utc
      )
      user.password = PASSWORD
      user.save
    end

    role = Role.where(name: role_name).first || Role.create(name: role_name)
    UserRole.find_or_create(user_id: user.id, role_id: role.id)
    profile.update(user_id: user.id) if profile && profile.user_id.nil?
    user
  end

  def point(longitude, latitude)
    Sequel.function(:point, longitude, latitude)
  end
end
