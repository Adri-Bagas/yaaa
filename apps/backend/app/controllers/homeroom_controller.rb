require 'csv'

# Wali kelas: attendance recap of their own kelas across every subject
class HomeroomController < Controller
  # GET /api/homeroom/groups
  def groups
    return halt_error(403, 'Kamu bukan wali kelas') unless scope.homeroom?

    groups = StudyGroup.where(id: scope.homeroom_group_ids).eager(:academic_year).order(:name).all
    counts = StudentEnrollment.active.where(study_group_id: groups.map(&:id)).group_and_count(:study_group_id)
                              .to_hash(:study_group_id, :count)
    json_response(groups.map do |g|
      { id: g.id, name: g.name, grade_level: g.grade_level, academic_year: g.academic_year&.year,
        students: counts.fetch(g.id, 0) }
    end)
  end

  # GET /api/homeroom/groups/:id/recap?from=&to=&subject_id=
  def recap
    group, from, to, error = load_range
    return error if error

    data = recap_data(group, from, to, request.params['subject_id'].to_s.empty? ? nil : request.params['subject_id'].to_i)
    json_response(data)
  end

  # GET /api/homeroom/groups/:id/recap.csv?from=&to=
  def recap_csv
    group, from, to, error = load_range
    return error if error

    data = recap_data(group, from, to, nil)
    csv = CSV.generate(col_sep: ',') do |rows|
      rows << ['NIS', 'Nama', 'Pertemuan', 'Hadir', 'Terlambat', 'Izin', 'Sakit', 'Alpa', 'Kehadiran (%)', 'Di bawah 75%']
      data[:students].each do |s|
        t = s[:tally]
        rows << [s[:nis], s[:name], t['total'], t['present'], t['late'], t['excused'], t['sick'], t['absent'],
                 t['percent'], s[:under_threshold] ? 'ya' : 'tidak']
      end
    end
    response['content-type'] = 'text/csv; charset=utf-8'
    response['content-disposition'] = %(attachment; filename="rekap-#{group.name.gsub(/[^\w-]/, '')}-#{from}-#{to}.csv")
    "﻿#{csv}" # BOM so spreadsheet apps read the names as UTF-8
  end

  # GET /api/homeroom/groups/:id/days/:date
  # Every lesson of the kelas on one date, with each student's status per lesson.
  def day
    group = homeroom_group
    return group if group.is_a?(String)

    date = Date.iso8601(params[:date].to_s)
    lessons = Schedule.live.where(study_group_id: group.id).eager(:subject, :teacher).order(:start_time).all
                      .select { |s| s.on?(date) }
    rows = Attendance.where(schedule_id: lessons.map(&:id), attendance_date: date).all
    by_student = rows.group_by(&:student_id)
    json_response({
      date: date.iso8601,
      group: { id: group.id, name: group.name },
      lessons: lessons.each_with_index.map do |s, i|
        { id: s.id, subject: s.subject&.name, teacher: s.teacher&.name, start_time: hhmm(s.start_time),
          end_time: hhmm(s.end_time), period: i + 1 }
      end,
      students: group.students.map do |st|
        { id: st.id, nis: st.local_student_id, name: st.name,
          statuses: by_student.fetch(st.id, []).to_h { |a| [a.schedule_id, a.status] } }
      end
    })
  rescue Date::Error
    halt_error(422, 'Tanggal tidak valid')
  end

  private

  def homeroom_group
    group = StudyGroup.live.first(id: params[:id])
    return halt_error(404, 'Kelas tidak ditemukan') unless group
    return halt_error(403, 'Kamu bukan wali kelas ini') unless scope.homeroom_of?(group.id)

    group
  end

  # The semester the date falls in starts on 1 July (Ganjil) or 1 January (Genap)
  def semester_start(date)
    Date.new(date.year, date.month >= 7 ? 7 : 1, 1)
  end

  def load_range
    group = homeroom_group
    return [nil, nil, nil, group] if group.is_a?(String)

    today = Date.today
    from = date_param('from', semester_start(today))
    to = date_param('to', today)
    return [nil, nil, nil, halt_error(422, 'Tanggal akhir sebelum tanggal awal')] if to < from
    return [nil, nil, nil, halt_error(422, 'Rentang paling panjang satu tahun')] if (to - from) > 366

    [group, from, to, nil]
  end

  def recap_data(group, from, to, subject_id)
    schedules = Schedule.where(study_group_id: group.id).eager(:subject, :teacher).all
    schedules_by_id = schedules.to_h { |s| [s.id, s] }
    students = group.students
    dataset = Attendance.where(schedule_id: schedules.map(&:id), student_id: students.map(&:id),
                               attendance_date: from..to)
    rows = dataset.select_map(%i[student_id schedule_id attendance_date status]).map do |sid, sch, date, status|
      { student_id: sid, schedule_id: sch, subject_id: schedules_by_id[sch].subject_id, date: date, status: status }
    end
    subject_rows = subject_id ? rows.select { |r| r[:subject_id] == subject_id } : rows
    recap = AttendanceRecap.new(subject_rows)
    tallies = recap.by_student(students.map(&:id))
    subject_tallies = AttendanceRecap.new(rows).by_subject

    student_list = students.map do |st|
      t = tallies[st.id]
      { id: st.id, nis: st.local_student_id, name: st.name, tally: t, under_threshold: AttendanceRecap.under_threshold?(t) }
    end
    student_list.sort_by! { |s| [s[:under_threshold] ? 0 : 1, s[:tally]['percent'] || 101, s[:name]] }

    subjects = schedules.group_by(&:subject_id).map do |sid, list|
      { id: sid, name: list.first.subject&.name, teachers: list.map { |s| s.teacher&.name }.compact.uniq,
        tally: subject_tallies.fetch(sid) { AttendanceRecap.tally([]) } }
    end.sort_by { |s| s[:name].to_s }

    {
      group: { id: group.id, name: group.name },
      from: from.iso8601, to: to.iso8601, subject_id: subject_id, threshold: AttendanceRecap::THRESHOLD,
      students: student_list,
      subjects: subjects,
      dates: recap.by_date.sort_by { |d, _| d }.reverse.map { |d, t| { date: d.iso8601, tally: t } }
    }
  end
end
