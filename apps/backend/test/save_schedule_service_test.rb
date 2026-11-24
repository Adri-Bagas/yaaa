require 'minitest/autorun'
require_relative '../app/services/save_schedule_service'

class SaveScheduleServiceTest < Minitest::Test
  def m(text) = SaveScheduleService.minutes(text)

  def test_reads_both_time_styles
    assert_equal 420, m('07.00')
    assert_equal 455, m('07:35')
    assert_nil m('7')
    assert_nil m('24.00')
    assert_nil m('07.60')
  end

  def test_overlap_is_half_open
    assert SaveScheduleService.overlap?(m('07.00'), m('08.20'), m('08.00'), m('09.00'))
    refute SaveScheduleService.overlap?(m('07.00'), m('08.20'), m('08.20'), m('09.40')), 'back-to-back lessons are fine'
    assert SaveScheduleService.overlap?(m('07.00'), m('10.00'), m('08.00'), m('09.00')), 'containment overlaps'
  end
end
