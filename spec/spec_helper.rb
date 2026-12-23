# frozen_string_literal: true

require 'foul_words'

module TextHelpers
  # The words found in a text, as they are written in it.
  def found(text, **) = filter.matches(text, **).map(&:word)

  # The lines of a table that the filter reads wrongly: the message of a failure is the list of them.
  def missed(table) = lines(table).reject { filter.foul?(_1) }

  def wrongly_found(table)
    lines(table).filter_map { |line| "#{line}: #{found(line).join(', ')}" if filter.foul?(line) }
  end

  def lines(table) = table.lines(chomp: true).flat_map { _1.include?(' / ') ? _1.split(' / ') : _1 }.reject(&:empty?)
end

RSpec.configure do |config|
  config.include TextHelpers
  config.disable_monkey_patching!
  config.order = :random
  config.expect_with(:rspec) { |expectations| expectations.syntax = :expect }
end
