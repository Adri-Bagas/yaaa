module Admin
  class SubjectsController < TimetableController
    def index
      authorize!('admin')
      json_response(Subject.active.order(:grade_level, :name).map { |record| SubjectSerializer.render_as_hash(record) })
    end

    def create
      authorize!('admin')
      render_service(SubjectService.call(:create, body: parse_json_object))
    end

    def update
      authorize!('admin')
      render_service(SubjectService.call(:update, id: params[:id], body: parse_json_object))
    end

    def destroy
      authorize!('admin')
      destroy_record { SubjectService.call(:destroy, id: params[:id]) }
    end
  end
end
