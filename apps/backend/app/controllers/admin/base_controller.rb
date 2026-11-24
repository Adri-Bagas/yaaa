module Admin
  # Base for TU (admin) endpoints: every action first checks the user is admin
  class BaseController < Controller
    def self.action(*names)
      names.each do |name|
        original = instance_method(name)
        define_method(name) do |*args|
          next halt_error(403, 'Hanya TU yang bisa mengelola data sekolah') unless scope.admin?

          original.bind_call(self, *args)
        end
      end
    end

    protected

    def body
      @body ||= parse_json
    end

    def text(key) = body[key].to_s.strip

    # Soft-deletes a row, or answers 404
    def soft_delete(model)
      row = model.first(id: params[:id], deleted_at: nil)
      return halt_error(404, 'Data tidak ditemukan') unless row

      row.update(deleted_at: Time.now)
      json_response({ id: row.id, deleted: true })
    end

    def save(row)
      row.save_changes
      yield row
    rescue Sequel::UniqueConstraintViolation
      halt_error(409, 'Data dengan nama itu sudah ada')
    rescue Sequel::ValidationFailed, Sequel::NotNullConstraintViolation, Sequel::CheckConstraintViolation
      halt_error(422, 'Lengkapi isian yang wajib')
    end
  end
end
