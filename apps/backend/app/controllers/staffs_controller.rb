# Controller for listing and editing staff (TU) profiles in the admin panel.
# Login accounts stay behind /api/admin/accounts; this endpoint only touches
# the staff profile row.
class StaffsController < Controller
  # GET /api/admin/staffs
  def index
    authorize!('admin', 'staff')
    render_service(Staffs::IndexService.call(query: request.params['q']))
  end

  # GET /api/admin/staffs/:id
  def show(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Staffs::ShowService.call(id: id))
  end

  # PUT /api/admin/staffs/:id
  def update(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Staffs::UpdateService.call(id: id, attributes: parse_json_object))
  end
end
