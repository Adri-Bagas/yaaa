# Routes for TU (admin): academic years, kelas, enrollments, people, catalog, schedules and accounts.
# Every controller action checks admin rights itself (Admin::BaseController.action).
class AdminRoutes < Roda
  plugin :json
  plugin :all_verbs

  route do |r|
    ctx = { user_id: env['yaaa.user_id'] }
    build = ->(klass, extra = {}) { klass.new(r, response, ctx.merge(extra)) }

    r.on 'academic-years' do
      r.post(Integer, 'activate') { |id| build.(Admin::AcademicYearsController, id: id).activate }
      r.get(true) { build.(Admin::AcademicYearsController).index }
      r.post(true) { build.(Admin::AcademicYearsController).create }
    end

    r.on 'study-groups' do
      r.get(Integer, 'students') { |id| build.(Admin::StudyGroupsController, id: id).students }
      r.put(Integer) { |id| build.(Admin::StudyGroupsController, id: id).update }
      r.get(true) { build.(Admin::StudyGroupsController).index }
      r.post(true) { build.(Admin::StudyGroupsController).create }
    end

    r.on 'enrollments' do
      r.delete(Integer) { |id| build.(Admin::EnrollmentsController, id: id).destroy }
      r.post(true) { build.(Admin::EnrollmentsController).create }
    end

    r.get('students') { build.(Admin::PeopleController).students }
    r.get('teachers') { build.(Admin::PeopleController).teachers }

    r.on 'subjects' do
      r.put(Integer) { |id| build.(Admin::CatalogController, id: id).update_subject }
      r.delete(Integer) { |id| build.(Admin::CatalogController, id: id).delete_subject }
      r.get(true) { build.(Admin::CatalogController).subjects }
      r.post(true) { build.(Admin::CatalogController).create_subject }
    end

    r.on 'rooms' do
      r.put(Integer) { |id| build.(Admin::CatalogController, id: id).update_room }
      r.delete(Integer) { |id| build.(Admin::CatalogController, id: id).delete_room }
      r.get(true) { build.(Admin::CatalogController).rooms }
      r.post(true) { build.(Admin::CatalogController).create_room }
    end

    r.on 'schedules' do
      r.put(Integer) { |id| build.(Admin::SchedulesController, id: id).update }
      r.delete(Integer) { |id| build.(Admin::SchedulesController, id: id).destroy }
      r.get(true) { build.(Admin::SchedulesController).index }
      r.post(true) { build.(Admin::SchedulesController).create }
    end

    r.on 'accounts' do
      r.post(Integer, 'password') { |id| build.(Admin::AccountsController, id: id).reset_password }
      r.post(Integer, 'active') { |id| build.(Admin::AccountsController, id: id).set_active }
      r.get(true) { build.(Admin::AccountsController).index }
      r.post(true) { build.(Admin::AccountsController).create }
    end
  end
end
