# frozen_string_literal: true

module Providers
  module Heroku
    class Apps
      def initialize(connection)
        @connection = connection
      end

      def names = repositories.keys

      def include?(app)
        repositories.key?(app)
      end

      def repository_for(app)
        repositories[app]
      end

      private

      attr_reader :connection

      def repositories
        @repositories ||= connection.setting_list('app_name').to_h do |entry|
          app, repository = entry.split('=', 2).map(&:strip)
          [app, repository.presence]
        end
      end
    end
  end
end
