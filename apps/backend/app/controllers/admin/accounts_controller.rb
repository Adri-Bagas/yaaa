module Admin
  # Controller for listing and managing login accounts in the admin panel.
  class AccountsController < Controller
    include Searchable

    SEARCH_COLUMNS = %i[name email].freeze
    LIST_LIMIT = 200

    # GET /api/admin/accounts
    def index
      authorize!('admin')

      dataset = apply_search(User.dataset, search_query, SEARCH_COLUMNS)
      users = dataset.eager(:roles).order(:name).limit(LIST_LIMIT).all

      json_response(Admin::AccountSerializer.render_as_hash(users))
    end

    # POST /api/admin/accounts
    def create
      authorize!('admin')
      render_service(Admin::CreateAccountService.call(attributes: parse_json_object))
    end

    # POST /api/admin/accounts/:id/password
    def password(id = params[:id])
      authorize!('admin')
      payload = parse_json_object
      render_service(
        Admin::ResetAccountPasswordService.call(
          id: id,
          password: payload['password']
        )
      )
    end

    # POST /api/admin/accounts/:id/active
    def active(id = params[:id])
      authorize!('admin')
      payload = parse_json_object
      render_service(
        Admin::SetAccountActiveService.call(
          id: id,
          actor: current_user,
          is_active: payload['is_active']
        )
      )
    end
  end
end
