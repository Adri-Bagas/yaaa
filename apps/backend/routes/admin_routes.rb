# Routes for admin CRUD (people, classes, and accounts)
class AdminRoutes < Roda
  plugin :json
  plugin :json_parser, content_type_regexp: /\Aapplication\/json\b/i
  plugin :indifferent_params
  plugin :halt
  plugin :all_verbs

  route do |r|
    # /api/admin/academic-years
    r.on 'academic-years' do
      # POST /api/admin/academic-years/:id/activate
      r.post Integer, 'activate' do |id|
        AcademicYearsController.new(r, response, r.params.merge(id: id)).activate
      end

      # GET /api/admin/academic-years & POST /api/admin/academic-years
      r.is do
        r.get { AcademicYearsController.new(r, response, r.params).index }
        r.post { AcademicYearsController.new(r, response, r.params).create }
      end
    end

    # /api/admin/study-groups
    r.on 'study-groups' do
      # GET /api/admin/study-groups/:id/students
      r.get Integer, 'students' do |id|
        StudyGroupsController.new(r, response, r.params.merge(id: id)).students
      end

      # PUT /api/admin/study-groups/:id
      r.is Integer do |id|
        r.get { StudyGroupsController.new(r, response, r.params.merge(id: id)).show }
        r.put { StudyGroupsController.new(r, response, r.params.merge(id: id)).update }
      end

      # GET /api/admin/study-groups & POST /api/admin/study-groups
      r.is do
        r.get { StudyGroupsController.new(r, response, r.params).index }
        r.post { StudyGroupsController.new(r, response, r.params).create }
      end
    end

    # /api/admin/enrollments
    r.on 'enrollments' do
      # DELETE /api/admin/enrollments/:id
      r.delete Integer do |id|
        EnrollmentsController.new(r, response, r.params.merge(id: id)).destroy
      end

      # POST /api/admin/enrollments
      r.is do
        r.post { EnrollmentsController.new(r, response, r.params).create }
      end
    end

    # /api/admin/attendance-recap
    r.on 'attendance-recap' do
      r.is do
        r.get { AttendanceRecapsController.new(r, response, r.params).index }
      end
    end

    # /api/admin/students
    r.on 'students' do
      # GET /api/admin/students/:id & PUT /api/admin/students/:id
      r.is Integer do |id|
        r.get { StudentsController.new(r, response, r.params.merge(id: id)).show }
        r.put { StudentsController.new(r, response, r.params.merge(id: id)).update }
      end

      # GET /api/admin/students
      r.is do
        r.get { StudentsController.new(r, response, r.params).index }
      end
    end

    # /api/admin/teachers
    r.on 'teachers' do
      # GET /api/admin/teachers/:id & PUT /api/admin/teachers/:id
      r.is Integer do |id|
        r.get { TeachersController.new(r, response, r.params.merge(id: id)).show }
        r.put { TeachersController.new(r, response, r.params.merge(id: id)).update }
      end

      # GET /api/admin/teachers
      r.is do
        r.get { TeachersController.new(r, response, r.params).index }
      end
    end

    # /api/admin/staffs
    r.on 'staffs' do
      # GET /api/admin/staffs/:id & PUT /api/admin/staffs/:id
      r.is Integer do |id|
        r.get { StaffsController.new(r, response, r.params.merge(id: id)).show }
        r.put { StaffsController.new(r, response, r.params.merge(id: id)).update }
      end

      # GET /api/admin/staffs
      r.is do
        r.get { StaffsController.new(r, response, r.params).index }
      end
    end

    # /api/admin/accounts
    r.on 'accounts' do
      # POST /api/admin/accounts/:id/password
      r.post Integer, 'password' do |id|
        AccountsController.new(r, response, r.params.merge(id: id)).password
      end

      # POST /api/admin/accounts/:id/active
      r.post Integer, 'active' do |id|
        AccountsController.new(r, response, r.params.merge(id: id)).active
      end

      # GET /api/admin/accounts & POST /api/admin/accounts
      r.is do
        r.get { AccountsController.new(r, response, r.params).index }
        r.post { AccountsController.new(r, response, r.params).create }
      end
    end

    # Part 2 owns subjects, rooms and schedules.
    r.run AdminTimetableRoutes
  end
end
