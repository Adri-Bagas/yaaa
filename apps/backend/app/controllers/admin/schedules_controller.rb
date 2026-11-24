module Admin
  # Weekly lessons of a kelas
  class SchedulesController < BaseController
    def index
      list = Schedule.live.eager(:subject, :teacher, :room, :study_group).order(:day_of_week, :start_time)
      list = list.where(study_group_id: request.params['study_group_id'].to_i) unless request.params['study_group_id'].to_s.empty?
      list = list.where(teacher_id: request.params['teacher_id'].to_i) unless request.params['teacher_id'].to_s.empty?
      json_response(list.all.map { |s| render(s) })
    end

    def create
      render_result(SaveScheduleService.call(params: body), status: 201) { |s| render(s.refresh) }
    end

    def update
      schedule = Schedule.find_live(params[:id])
      return halt_error(404, 'Jadwal tidak ditemukan') unless schedule

      render_result(SaveScheduleService.call(params: body, schedule: schedule)) { |s| render(s.refresh) }
    end

    # Soft delete keeps the attendance history of the lesson
    def destroy
      soft_delete(Schedule)
    end

    action :index, :create, :update, :destroy

    private

    def render(s)
      { id: s.id, study_group_id: s.study_group_id, study_group: s.study_group&.name,
        subject_id: s.subject_id, subject: s.subject&.name, teacher_id: s.teacher_id, teacher: s.teacher&.name,
        room_id: s.room_id, room: s.room&.name, day_of_week: s.day_of_week == 0 ? 7 : s.day_of_week,
        start_time: hhmm(s.start_time), end_time: hhmm(s.end_time) }
    end
  end
end
