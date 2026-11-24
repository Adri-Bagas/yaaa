module Admin
  # Login accounts: create, find, deactivate and reset password
  class AccountsController < BaseController
    def index
      list = User.where(deleted_at: nil).order(:name).eager(:roles)
      q = request.params['q'].to_s.strip
      unless q.empty?
        pattern = "%#{list.escape_like(q)}%"
        list = list.where(Sequel.|(Sequel.ilike(:name, pattern), Sequel.ilike(:email, pattern)))
      end
      json_response(list.limit(200).all.map { |u| render(u) })
    end

    def create
      render_result(CreateAccountService.call(body), status: 201) { |u| render(u.refresh) }
    end

    # POST /api/admin/accounts/:id/password  { password }
    def reset_password
      user = User.first(id: params[:id], deleted_at: nil)
      return halt_error(404, 'Akun tidak ditemukan') unless user

      render_result(ResetPasswordService.call(user: user, password: body['password'])) { |u| render(u) }
    end

    # POST /api/admin/accounts/:id/active  { is_active }
    def set_active
      user = User.first(id: params[:id], deleted_at: nil)
      return halt_error(404, 'Akun tidak ditemukan') unless user
      return halt_error(422, 'Kamu tidak bisa menonaktifkan akunmu sendiri') if user.id == scope.user_id && !body['is_active']

      user.update(is_active: body['is_active'] ? true : false)
      json_response(render(user))
    end

    action :index, :create, :reset_password, :set_active

    private

    def render(u)
      { id: u.id, name: u.name, email: u.email, is_active: u.is_active, roles: u.roles.map(&:name).sort,
        last_login_at: u.last_login_at&.iso8601 }
    end
  end
end
