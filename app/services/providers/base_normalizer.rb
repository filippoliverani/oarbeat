# frozen_string_literal: true

module Providers
  class BaseNormalizer
    class_attribute :handlers, instance_writer: false, default: {}

    def self.handle(event_type, with:)
      self.handlers = handlers.merge(event_type => with)
    end

    def call(event)
      return :ignored unless (handler = handlers[event.event_type])

      send(handler, event.payload)
    end

    protected

    def upsert(model, attrs, unique_by:)
      present_attrs = attrs.compact
      model.upsert(present_attrs, unique_by:) # rubocop:disable Rails/SkipsModelValidations -- nil-dropping upsert keeps stored values
      model.find_by!(unique_by => present_attrs.fetch(unique_by))
    end

    def connection
      ProviderConnection.for(provider_name)
    end

    def provider_name
      self.class.module_parent_name.demodulize.underscore
    end
  end
end
