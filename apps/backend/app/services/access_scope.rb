# What one user may see and change. Every teacher, homeroom and admin endpoint asks this object
# and answers 403 when it says no.
#
# Build it from the database with AccessScope.for(user_id); tests build it directly.
class AccessScope
  attr_reader :user_id, :teacher_id, :student_id, :taught_group_ids, :homeroom_group_ids

  def self.for(user_id)
    user = User.first(id: user_id, deleted_at: nil)
    return new(user_id: nil) unless user

    teacher = Teacher.for_user(user.id)
    student = Student.for_user(user.id)
    new(
      user_id: user.id,
      teacher_id: teacher&.id,
      student_id: student&.id,
      taught_group_ids: teacher ? Schedule.live.where(teacher_id: teacher.id).distinct.select_map(:study_group_id) : [],
      homeroom_group_ids: teacher ? StudyGroup.live.where(homeroom_teacher_id: teacher.id).select_map(:id) : [],
      admin: Staff.where(user_id: user.id, deleted_at: nil).any? || user.roles_dataset.where(name: 'admin').any?
    )
  end

  def initialize(user_id:, teacher_id: nil, student_id: nil, taught_group_ids: [], homeroom_group_ids: [], admin: false)
    @user_id = user_id
    @teacher_id = teacher_id
    @student_id = student_id
    @taught_group_ids = taught_group_ids
    @homeroom_group_ids = homeroom_group_ids
    @admin = admin
  end

  def admin? = @admin
  def teacher? = !teacher_id.nil?
  def student? = !student_id.nil?
  def homeroom? = homeroom_group_ids.any?

  def roles
    [('student' if student?), ('teacher' if teacher?), ('homeroom' if homeroom?), ('admin' if admin?)].compact
  end

  # Groups whose students this teacher may see: the ones they teach plus the ones they are wali of
  def visible_group_ids
    (taught_group_ids + homeroom_group_ids).uniq
  end

  def sees_group?(group_id)
    visible_group_ids.include?(group_id)
  end

  def homeroom_of?(group_id)
    homeroom_group_ids.include?(group_id)
  end

  # Roster and corrections: the lesson's own teacher, or the wali of its group
  def manages_schedule?(schedule)
    return false unless teacher?

    schedule.teacher_id == teacher_id || homeroom_of?(schedule.study_group_id)
  end

  # Excused/sick review: any teacher of the student's group, or its wali
  def reviews_group?(group_id)
    teacher? && !group_id.nil? && sees_group?(group_id)
  end
end
