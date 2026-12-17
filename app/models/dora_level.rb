# frozen_string_literal: true

class DoraLevel
  SOURCE = 'Accelerate State of DevOps Report 2023'

  Level = Data.define(:name, :range, :description)

  LEVELS = {
    deploys: [Level.new('Elite', ...1.0, 'More than one a day'), Level.new('High', ..7.0, 'At least one a week'),
              Level.new('Medium', ..30.0, 'At least one a month'), Level.new('Low', 30.0.., 'Fewer than one a month')],
    lead_time: [Level.new('Elite', ...24.0, 'Under one day'), Level.new('High', ...168.0, 'Under one week'),
                Level.new('Medium', ...720.0, 'Under one month'), Level.new('Low', 720.0.., 'One month or more')],
    change_failure_rate: [Level.new('Elite', ..5.0, '5% or less'), Level.new('High', ..10.0, '10% or less'),
                          Level.new('Medium', ..15.0, '15% or less'), Level.new('Low', 15.0.., 'Over 15%')],
    time_to_restore: [Level.new('Elite', ...60.0, 'Under one hour'), Level.new('High', ...1440.0, 'Under one day'),
                      Level.new('Medium', ...10_080.0, 'Under one week'),
                      Level.new('Low', 10_080.0.., 'One week or more')]
  }.freeze

  def self.for(metric, value)
    return if value.nil?

    LEVELS.fetch(metric).find { it.range.cover?(value) }&.name
  end
end
