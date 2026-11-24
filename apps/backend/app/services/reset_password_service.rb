# TU sets a new temporary password for an account
class ResetPasswordService
  def self.call(user:, password:)
    password = password.to_s
    if password.length < CreateAccountService::MIN_PASSWORD
      return ServiceResult.fail(:invalid, "Kata sandi minimal #{CreateAccountService::MIN_PASSWORD} karakter")
    end

    user.password = password
    user.save_changes
    ServiceResult.ok(user)
  end
end
