# Routes for admin CRUD (people, classes, and accounts)
class AdminRoutes < Roda
  plugin :json
  plugin :halt
  plugin :all_verbs

  route do |r|
    # /api/admin/academic-years
    r.on 'academic-years' do
      # POST /api/admin/academic-years/:id/activate
      r.post Integer, 'activate' do |id|
        Admin::AcademicYearsController.new(r, response, r.params.merge(id: id)).activate
      end

      # GET /api/admin/academic-years & POST /api/admin/academic-years
      r.is do
        r.get { Admin::AcademicYearsController.new(r, response, r.params).index }
        r.post { Admin::AcademicYearsController.new(r, response, r.params).create }
      end
    end

    # /api/admin/study-groups
    r.on 'study-groups' do
      # GET /api/admin/study-groups/:id/students
      r.get Integer, 'students' do |id|
        Admin::StudyGroupsController.new(r, response, r.params.merge(id: id)).students
      end

      # PUT /api/admin/study-groups/:id
      r.put Integer do |id|
        Admin::StudyGroupsController.new(r, response, r.params.merge(id: id)).update
      end

      # GET /api/admin/study-groups & POST /api/admin/study-groups
      r.is do
        r.get { Admin::StudyGroupsController.new(r, response, r.params).index }
        r.post { Admin::StudyGroupsController.new(r, response, r.params).create }
      end
    end

    # /api/admin/enrollments
    r.on 'enrollments' do
      # DELETE /api/admin/enrollments/:id
      r.delete Integer do |id|
        Admin::EnrollmentsController.new(r, response, r.params.merge(id: id)).destroy
      end

      # POST /api/admin/enrollments
      r.is do
        r.post { Admin::EnrollmentsController.new(r, response, r.params).create }
      end
    end

    # /api/admin/students
    r.on 'students' do
      # GET /api/admin/students
      r.is do
        r.get { Admin::StudentsController.new(r, response, r.params).index }
      end
    end

    # /api/admin/teachers
    r.on 'teachers' do
      # GET /api/admin/teachers
      r.is do
        r.get { Admin::TeachersController.new(r, response, r.params).index }
      end
    end

    # /api/admin/accounts
    r.on 'accounts' do
      # POST /api/admin/accounts/:id/password
      r.post Integer, 'password' do |id|
        Admin::AccountsController.new(r, response, r.params.merge(id: id)).password
      end

      # POST /api/admin/accounts/:id/active
      r.post Integer, 'active' do |id|
        Admin::AccountsController.new(r, response, r.params.merge(id: id)).active
      end

      # GET /api/admin/accounts & POST /api/admin/accounts
      r.is do
        r.get { Admin::AccountsController.new(r, response, r.params).index }
        r.post { Admin::AccountsController.new(r, response, r.params).create }
      end
    end

    # Part 2 owns subjects, rooms and schedules. It is loaded once its file exists.
    r.run AdminTimetableRoutes if defined?(AdminTimetableRoutes)
  end
end
