# Controller for listing and managing login accounts in the admin panel.
class AccountsController < Controller
  # GET /api/admin/accounts
  def index
    authorize!('admin')

    dataset = Helpers::Searchable.apply(User.dataset, request.params['q'], User::SEARCH_COLUMNS)
    users = dataset.eager(:roles).order(:name).all

    json_response(AccountSerializer.render_as_hash(users))
  end

  # POST /api/admin/accounts
  def create
    authorize!('admin')
    render_service(Accounts::CreateService.call(attributes: parse_json_object))
  end

  # POST /api/admin/accounts/:id/password
  def password(id = params[:id])
    authorize!('admin')
    payload = parse_json_object
    render_service(
      Accounts::ResetPasswordService.call(
        id: id,
        password: payload['password'].to_s
      )
    )
  end

  # POST /api/admin/accounts/:id/active
  def active(id = params[:id])
    authorize!('admin')
    payload = parse_json_object
    render_service(
      Accounts::SetActiveService.call(
        id: id,
        actor: current_user,
        is_active: payload['is_active']
      )
    )
  end
end