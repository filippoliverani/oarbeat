# frozen_string_literal: true

class ListSort
  Column = Data.define(:key, :label, :sql, :kind)

  WORDS = { time: %w[newest oldest], count: %w[most fewest], duration: %w[longest shortest],
            score: %w[highest lowest] }.freeze
  DIRECTIONS = %w[desc asc].freeze

  attr_reader :columns, :direction, :key

  def self.from_params(params, columns:, default:)
    keys = columns.map(&:key)
    raise ArgumentError, "default sort #{default.inspect} is not one of #{keys.inspect}" unless keys.include?(default)

    key = params[:sort]
    key = default unless keys.include?(key)
    new(columns:, key:, direction: params[:dir] == 'asc' ? 'asc' : 'desc')
  end

  def initialize(columns:, key:, direction:)
    @columns = columns
    @key = key
    @direction = direction
  end

  def column(key) = columns.find { it.key == key }

  def current?(key) = self.key == key

  def apply(relation, tiebreaker: relation.arel_table[:id].desc)
    relation.order(Arel.sql(current_column.sql).public_send(direction).nulls_last).order(tiebreaker)
  end

  def link_params(key)
    { 'sort' => key, 'dir' => current?(key) && direction == 'desc' ? 'asc' : 'desc' }
  end

  def aria_sort = direction == 'asc' ? 'ascending' : 'descending'

  def description = describe(current_column, direction)

  def choices
    columns.flat_map do |column|
      DIRECTIONS.map { |direction| [describe(column, direction), { 'sort' => column.key, 'dir' => direction }] }
    end
  end

  private

  def current_column = column(key)

  def describe(column, direction)
    "#{column.label}, #{WORDS.fetch(column.kind)[DIRECTIONS.index(direction)]} first"
  end
end
