require 'blueprinter'

# The homeroom recap hash, plus the CSV the wali can download.
class RecapSerializer < Blueprinter::Base
  field :group do |recap|
    recap[:group]
  end

  field :from do |recap|
    recap[:from].iso8601
  end

  field :to do |recap|
    recap[:to].iso8601
  end

  field :subject_id do |recap|
    recap[:subject_id]
  end

  field :threshold do |recap|
    recap[:threshold]
  end

  field :students do |recap|
    recap[:students]
  end

  field :subjects do |recap|
    recap[:subjects]
  end

  field :dates do |recap|
    recap[:dates].map do |entry|
      { date: entry[:date].iso8601, tally: entry[:tally] }
    end
  end

  HEADER = [
    'NIS', 'Nama', 'Pertemuan', 'Hadir', 'Terlambat', 'Izin', 'Sakit', 'Alpa',
    'Kehadiran (%)', 'Di bawah 75%'
  ].freeze

  def self.to_csv(recap)
    rows = [HEADER]
    recap[:students].each do |student|
      tally = student[:tally]
      rows << [
        student[:nis],
        student[:name],
        tally['total'],
        tally['present'],
        tally['late'],
        tally['excused'],
        tally['sick'],
        tally['absent'],
        tally['percent'],
        student[:under_threshold] ? 'ya' : 'tidak'
      ]
    end

    "\uFEFF#{rows.map { |row| row.map { |cell| csv_cell(cell) }.join(',') }.join("\n")}\n"
  end

  def self.csv_cell(value)
    text = value.to_s
    return text unless text.match?(/[",\n\r]/)

    %("#{text.gsub('"', '""')}")
  end

  def self.filename(recap)
    name = recap[:group][:name].to_s.gsub(/[^\w-]/, '')
    "rekap-#{name}-#{recap[:from].iso8601}-#{recap[:to].iso8601}.csv"
  end
end
