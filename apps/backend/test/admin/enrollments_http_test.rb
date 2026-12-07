require_relative "../test_helper"
require "rack/mock"
require "json"
require "roda"

require_relative "../../app"

# Covers the controller-level routing between the two enrollment services:
# a new enrollment goes through CreateService, while a student who already has
# an enrollment in the academic year goes through UpdateService.
class EnrollmentsHttpTest < PostgresTest
  APP = Middleware::Authenticate.new(App.app)

  def setup
    super
    admin = create_user(name: "Admin User")
    assign_role(admin, "admin")
    keys = create_device(user: admin)
    @jwt = Helpers::JwtHelper.issue(user: admin, device: keys.device)

    @year = create_academic_year
    @group_7a = create_group(academic_year: @year)
    @group_7b = create_group(academic_year: @year)
    @student = create_student
  end

  def test_second_post_moves_the_existing_enrollment
    created = post_enrollment(@group_7a)
    assert_equal 201, created.status
    assert_equal @group_7a.id, JSON.parse(created.body)["study_group_id"]

    moved = post_enrollment(@group_7b)
    assert_equal 200, moved.status
    assert_equal @group_7b.id, JSON.parse(moved.body)["study_group_id"]

    enrollments = StudentEnrollment.where(student_id: @student.id).all
    assert_equal 1, enrollments.size
    assert_equal @group_7b.id, enrollments.first.study_group_id
    assert_equal "active", enrollments.first.status
    assert_nil enrollments.first.deleted_at
  end

  def test_second_post_reactivates_a_soft_deleted_enrollment
    enrollment = create_enrollment(student: @student, group: @group_7a, academic_year: @year)
    enrollment.update(deleted_at: Time.now.utc, status: "promoted")

    moved = post_enrollment(@group_7b)
    assert_equal 200, moved.status

    enrollment.refresh
    assert_equal @group_7b.id, enrollment.study_group_id
    assert_equal "active", enrollment.status
    assert_nil enrollment.deleted_at
  end

  def test_unknown_study_group_returns_404
    response = Rack::MockRequest.new(APP).post(
      "/api/admin/enrollments",
      input: JSON.generate(student_id: @student.id, study_group_id: 999_999),
      "CONTENT_TYPE" => "application/json",
      "HTTP_AUTHORIZATION" => "Bearer #{@jwt}"
    )

    assert_equal 404, response.status
    assert_equal ["study_group_not_found"], JSON.parse(response.body)["errors"]
  end

  private

  def post_enrollment(group)
    Rack::MockRequest.new(APP).post(
      "/api/admin/enrollments",
      input: JSON.generate(student_id: @student.id, study_group_id: group.id),
      "CONTENT_TYPE" => "application/json",
      "HTTP_AUTHORIZATION" => "Bearer #{@jwt}"
    )
  end
end
