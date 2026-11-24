# Demo school for local development only: `bundle exec rake db:seed` on an empty, migrated database.
# Past attendance is generated with the attendance window rule, so check-in times always match their status.
# Every account's password is "hadirku123".
#
# DEMO_OPEN_NOW=1 adds an extra lesson for today that opens in five minutes, to see live screens at any hour.

abort 'Refusing to seed in production' if ENV['RACK_ENV'] == 'production'
abort 'Database already has users; seed only an empty database' if User.any?

rng = Random.new(42)
PASSWORD = 'hadirku123'.freeze
today = Date.today
now = Time.now

def account(kind, name, email, extra = {})
  result = CreateAccountService.call({ 'kind' => kind, 'name' => name, 'email' => email, 'password' => PASSWORD }.merge(extra))
  raise "seed #{email}: #{result.errors.inspect}" unless result.success?

  result.value
end

DB.transaction do
  year = AcademicYear.create(year: '2026/2027', is_active: true)
  AcademicYear.create(year: '2025/2026', is_active: false)

  account('admin', 'Rahmat Hidayat', 'tu@hadirku.test', 'employee_number' => 'TU-001')
  teachers = [
    ['Sari Wulandari', 'sari@hadirku.test', '198703122010012001'],
    ['Budi Santoso', 'budi@hadirku.test', '198105222008011003'],
    ['Dewi Lestari', 'dewi@hadirku.test', '199001172015032002'],
    ['Agus Pratama', 'agus@hadirku.test', '198512302011011004']
  ].map { |name, email, nip| Teacher.for_user(account('teacher', name, email, 'employee_number' => nip).id) }
  sari, budi, dewi, agus = teachers

  g7a = StudyGroup.create(name: '7A', grade_level: 7, academic_year_id: year.id, homeroom_teacher_id: sari.id)
  g7b = StudyGroup.create(name: '7B', grade_level: 7, academic_year_id: year.id, homeroom_teacher_id: budi.id)

  names = {
    g7a => ['Aditya Nugroho', 'Bunga Citra Lestari', 'Cahya Ramadhan', 'Dinda Ayu Permatasari', 'Eko Saputra',
            'Fitri Handayani', 'Galih Prakoso', 'Hana Salsabila', 'Ilham Maulana', 'Jihan Aulia Rahmawati',
            'Kevin Wijaya', 'Laras Sekar Kinasih', 'Muhammad Rizky Alfarizi Pratama Putra', 'Nadia Putri'],
    g7b => ['Oktaviani Sari', 'Putra Mahendra', 'Qori Amalia', 'Rafi Ahmad', 'Siti Nurhaliza', 'Taufik Hidayat',
            'Umi Kalsum', 'Vino Bastian', 'Wulan Dari', 'Yusuf Habibi']
  }
  nis = 2600
  names.each do |group, list|
    list.each do |name|
      nis += 1
      email = "#{name.downcase.split.first(2).join('.')}@siswa.hadirku.test"
      user = account('student', name, email, 'local_student_id' => nis.to_s,
                                              'national_student_id' => format('00%08d', 12_000_000 + nis),
                                              'cohort_year' => '2026')
      StudentEnrollment.create(student_id: Student.for_user(user.id).id, study_group_id: group.id,
                               academic_year_id: year.id, status: 'active')
    end
  end

  venue = Venue.create(name: 'Gedung A')
  rooms = %w[R.\ 7A R.\ 7B Lab\ IPA Lapangan].map { |n| Room.create(name: n, venue_id: venue.id) }
  r7a, r7b, lab, field = rooms
  subjects = ['Matematika', 'Bahasa Indonesia', 'IPA', 'IPS', 'Bahasa Inggris', 'PJOK', 'Seni Budaya', 'PKn']
             .to_h { |n| [n, Subject.create(name: n, grade_level: 7)] }

  slots = [%w[07:00 08:20], %w[08:20 09:40], %w[10:00 11:20], %w[11:20 12:40], %w[13:10 14:30]]
  week = {
    g7a => {
      1 => [['Matematika', sari, r7a], ['Bahasa Indonesia', budi, r7a], ['IPA', dewi, lab], ['PKn', agus, r7a]],
      2 => [['Bahasa Inggris', agus, r7a], ['Matematika', sari, r7a], ['IPS', budi, r7a], ['PJOK', dewi, field], ['Seni Budaya', sari, r7a]],
      3 => [['IPA', dewi, lab], ['Bahasa Indonesia', budi, r7a], ['Matematika', sari, r7a], ['IPS', budi, r7a]],
      4 => [['PKn', agus, r7a], ['Bahasa Inggris', agus, r7a], ['IPA', dewi, lab], ['Matematika', sari, r7a]],
      5 => [['Bahasa Indonesia', budi, r7a], ['Seni Budaya', sari, r7a], ['PJOK', dewi, field]]
    },
    g7b => {
      1 => [['Bahasa Indonesia', budi, r7b], ['Matematika', sari, r7b], ['IPS', agus, r7b], ['IPA', dewi, lab]],
      2 => [['Matematika', sari, r7b], ['IPA', dewi, lab], ['Bahasa Inggris', agus, r7b], ['IPS', budi, r7b]],
      3 => [['Bahasa Indonesia', budi, r7b], ['PJOK', dewi, field], ['Matematika', sari, r7b], ['PKn', agus, r7b]],
      4 => [['IPA', dewi, lab], ['Matematika', sari, r7b], ['Bahasa Indonesia', budi, r7b], ['Seni Budaya', agus, r7b]],
      5 => [['Bahasa Inggris', agus, r7b], ['PKn', agus, r7b], ['IPS', budi, r7b]]
    }
  }
  week.each do |group, days|
    days.each do |day, lessons|
      lessons.each_with_index do |(subject, teacher, room), i|
        Schedule.create(study_group_id: group.id, subject_id: subjects[subject].id, teacher_id: teacher.id,
                        room_id: room.id, day_of_week: day, start_time: slots[i][0], end_time: slots[i][1])
      end
    end
  end

  if ENV['DEMO_OPEN_NOW']
    start = now + 5 * 60
    finish = start + 40 * 60
    if finish.to_date == today
      Schedule.create(study_group_id: g7a.id, subject_id: subjects['IPA'].id, teacher_id: sari.id, room_id: lab.id,
                      day_of_week: today.wday.zero? ? 7 : today.wday,
                      start_time: start.strftime('%H:%M'), end_time: finish.strftime('%H:%M'))
    end
  end

  # Attendance from 1 November until now, following the window rule
  weights = { 'present' => 82, 'late' => 8, 'sick' => 3, 'excused' => 2, 'absent' => 5 }
  # Two students who skip often, so the homeroom recap has someone under 75%
  truants = Student.where(name: ['Ilham Maulana', 'Vino Bastian']).select_map(:id)
  truant_weights = { 'present' => 52, 'late' => 14, 'sick' => 4, 'excused' => 2, 'absent' => 28 }
  pick = lambda do |student_id|
    roll = rng.rand(100)
    (truants.include?(student_id) ? truant_weights : weights).find { |_, w| (roll -= w).negative? }.first
  end
  at = ->(date, time, minutes) { Time.new(date.year, date.month, date.day, time.hour, time.min) + minutes * 60 }

  (Date.new(2026, 11, 2)..today).each do |date|
    Schedule.live.all.select { |s| s.on?(date) }.each do |s|
      window = s.window_on(date)
      next if date == today && !window.over?(now) && window.state_at(now) == :upcoming

      s.active_student_ids.each do |student_id|
        status = pick.call(student_id)
        if date == today && !window.over?(now)
          # Lesson still running: only on-time or late check-ins so far, the rest have not checked in
          next unless window.state_at(now) == :open || window.state_at(now) == :closed
          next if rng.rand(100) < 35

          status = rng.rand(100) < 85 ? 'present' : 'late'
        end
        check_in = case status
                   when 'present' then at.(date, s.start_time, -rng.rand(0..9))
                   when 'late' then at.(date, s.start_time, rng.rand(1..15))
                   end
        if check_in && date == today && check_in > now
          next
        end

        Attendance.create(student_id: student_id, schedule_id: s.id, attendance_date: date, status: status,
                          check_in_time: check_in)
      end
    end
  end

  # Two requests waiting for review, one with a proof file
  upload_dir = CreateAttendanceRequestService.upload_dir
  FileUtils.mkdir_p(upload_dir)
  proof = "#{SecureRandom.uuid}.png"
  # 1x1 PNG placeholder; a real request carries the student's letter
  File.binwrite(File.join(upload_dir, proof),
                ['89504e470d0a1a0a0000000d4948445200000001000000010806000000' \
                 '1f15c4890000000d49444154789c6360f8cfc0000003010100c9fe92ef0000000049454e44ae426082'].pack('H*'))
  first_7a = g7a.students
  RequestAttendance.create(student_id: first_7a[2].id, start_date: today, end_date: today + 1, request_status: 'sick',
                           request_reason: 'Demam sejak semalam, sudah ke puskesmas', file_url: "uploads/#{proof}",
                           status: 'on_review')
  RequestAttendance.create(student_id: first_7a[5].id, start_date: today + 2, request_status: 'excused',
                           request_reason: 'Menghadiri pernikahan kakak di Bandung', status: 'on_review')
  RequestAttendance.create(student_id: g7b.students[1].id, start_date: today, request_status: 'excused',
                           request_reason: 'Mengurus surat pindah domisili bersama orang tua', status: 'on_review')
end

puts 'Seeded demo school. Accounts (password hadirku123): tu@hadirku.test, sari@hadirku.test (wali 7A), ' \
     'budi@hadirku.test (wali 7B), dewi@hadirku.test, agus@hadirku.test, aditya.nugroho@siswa.hadirku.test'
