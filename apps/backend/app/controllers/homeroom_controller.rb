# Wali kelas: their groups, an attendance recap, and one day of lessons.
class HomeroomController < Controller
  # GET /api/homeroom/groups
  def groups
    authorize!

    result = Homeroom::GroupListService.call(user: current_user)
    return render_service(result) if result.failure?

    json_response(
      HomeroomGroupSerializer.render_as_hash(
        result.data[:groups],
        counts: result.data[:counts]
      )
    )
  end

  # GET /api/homeroom/groups/:id/recap?from=&to=&subject_id=
  def recap
    authorize!

    result = recap_service
    return render_service(result) if result.failure?

    json_response(RecapSerializer.render_as_hash(result.data))
  end

  # GET /api/homeroom/groups/:id/recap.csv?from=&to=
  def recap_csv
    authorize!

    result = recap_service
    return render_service(result) if result.failure?

    response['Content-Type'] = 'text/csv; charset=utf-8'
    response['Content-Disposition'] = %(attachment; filename="#{RecapSerializer.filename(result.data)}")
    RecapSerializer.to_csv(result.data)
  end

  # GET /api/homeroom/groups/:id/days/:date
  def day
    authorize!

    result = Homeroom::DayService.call(
      user: current_user,
      group_id: params[:id],
      date: params[:date]
    )
    return render_service(result) if result.failure?

    json_response(result.data)
  end

  private

  def recap_service
    Homeroom::RecapService.call(
      user: current_user,
      group_id: params[:id],
      from: params['from'],
      to: params['to'],
      subject_id: params['subject_id']
    )
  end
end
