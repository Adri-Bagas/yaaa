module Admin
  # Mata pelajaran and ruang: small lists with a name (and tingkat for subjects, gedung for rooms)
  class CatalogController < BaseController
    def subjects
      json_response(Subject.where(deleted_at: nil).order(:grade_level, :name).all.map { |s| subject_json(s) })
    end

    def create_subject
      subject = Subject.new
      assign_subject(subject) || save(subject) { |s| json_response(subject_json(s), status: 201) }
    end

    def update_subject
      subject = Subject.first(id: params[:id], deleted_at: nil)
      return halt_error(404, 'Mapel tidak ditemukan') unless subject

      assign_subject(subject) || save(subject) { |s| json_response(subject_json(s)) }
    end

    def delete_subject
      return halt_error(409, 'Mapel ini masih dipakai di jadwal') if Schedule.live.where(subject_id: params[:id]).any?

      soft_delete(Subject)
    end

    def rooms
      json_response(Room.where(deleted_at: nil).eager(:venue).order(:name).all.map { |r| room_json(r) })
    end

    def create_room
      room = Room.new
      assign_room(room) || save(room) { |r| json_response(room_json(r), status: 201) }
    end

    def update_room
      room = Room.first(id: params[:id], deleted_at: nil)
      return halt_error(404, 'Ruang tidak ditemukan') unless room

      assign_room(room) || save(room) { |r| json_response(room_json(r.refresh)) }
    end

    def delete_room
      return halt_error(409, 'Ruang ini masih dipakai di jadwal') if Schedule.live.where(room_id: params[:id]).any?

      soft_delete(Room)
    end

    action :subjects, :create_subject, :update_subject, :delete_subject,
           :rooms, :create_room, :update_room, :delete_room

    private

    def assign_subject(subject)
      name = text('name')
      grade = body['grade_level'].to_i
      return halt_error(422, 'Nama mapel wajib diisi') if name.empty?
      return halt_error(422, 'Tingkat harus 1 sampai 12') unless (1..12).cover?(grade)

      subject.set(name: name, grade_level: grade)
      nil
    end

    def assign_room(room)
      name = text('name')
      venue_name = text('venue')
      return halt_error(422, 'Nama ruang wajib diisi') if name.empty?
      return halt_error(422, 'Nama gedung wajib diisi') if venue_name.empty?

      venue = Venue.first(name: venue_name, deleted_at: nil) || Venue.create(name: venue_name)
      room.set(name: name, venue_id: venue.id)
      nil
    end

    def subject_json(s) = { id: s.id, name: s.name, grade_level: s.grade_level }
    def room_json(r) = { id: r.id, name: r.name, venue: r.venue&.name }
  end
end
