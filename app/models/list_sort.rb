# frozen_string_literal: true

class ListSort
  Column = Data.define(:key, :label, :sql, :kind, :value, :few) do
    def initialize(sql: nil, value: nil, few: ->(_) { false }, **) = super
  end

  ORDERS = { time: { 'desc' => 'newest first', 'asc' => 'oldest first' },
             count: { 'desc' => 'most first', 'asc' => 'fewest first' },
             duration: { 'desc' => 'longest first', 'asc' => 'shortest first' },
             score: { 'desc' => 'highest first', 'asc' => 'lowest first' },
             size: { 'desc' => 'largest first', 'asc' => 'smallest first' },
             name: { 'asc' => 'A to Z', 'desc' => 'Z to A' } }.freeze

  attr_reader :columns, :direction, :key

  def self.from_params(params, columns:, default:)
    keys = columns.map(&:key)
    raise ArgumentError, "default sort #{default.inspect} is not one of #{keys.inspect}" unless keys.include?(default)

    key = params[:sort]
    key = default unless keys.include?(key)
    new(columns:, key:, direction: params[:dir])
  end

  def initialize(columns:, key:, direction:)
    @columns = columns
    @key = key
    directions = orders(current_column).keys
    @direction = directions.include?(direction) ? direction : directions.first
  end

  def column(key) = columns.find { it.key == key }

  def current?(key) = self.key == key

  def apply(relation, tiebreaker: relation.arel_table[:id].desc)
    relation.order(Arel.sql(current_column.sql).public_send(direction).nulls_last).order(tiebreaker)
  end

  def sort(records)
    present, missing = records.partition(&current_column.value)
    few, enough = present.partition(&current_column.few)
    rank(enough) + rank(few) + missing
  end

  def link_params(key)
    first, second = orders(column(key)).keys
    { 'sort' => key, 'dir' => current?(key) && direction == first ? second : first }
  end

  def aria_sort = direction == 'asc' ? 'ascending' : 'descending'

  def description = describe(current_column, direction)

  def choices = columns.flat_map { choices_for(it) }

  private

  def current_column = column(key)

  def choices_for(column)
    orders(column).keys.map do |direction|
      [describe(column, direction), { 'sort' => column.key, 'dir' => direction }]
    end
  end

  def rank(records)
    value = current_column.value
    sign = direction == 'asc' ? 1 : -1
    ranked = records.each_with_index.sort do |(record, index), (other, other_index)|
      (sign * (value.call(record) <=> value.call(other))).nonzero? || index <=> other_index
    end
    ranked.map(&:first)
  end

  def orders(column) = ORDERS.fetch(column.kind)

  def describe(column, direction) = "#{column.label}, #{orders(column).fetch(direction)}"
end
