# frozen_string_literal: true

module Mcp
  module Tools
    module Toolsets
      ALWAYS_ON  = %i[meta].freeze
      DEFAULT    = %i[core merge_requests work_items repository ci duo_agent_platform].freeze
      OPT_IN     = %i[wikis code_security orbit observability].freeze
      ALL        = (ALWAYS_ON + DEFAULT + OPT_IN).freeze
      UNASSIGNED = :unassigned

      def self.parse(header_value)
        recognized, invalid = partition_names(header_value)
        ::Gitlab::Mcp::Logger.build.warn(message: 'Ignoring unknown MCP toolsets', names: invalid) if invalid.any?

        validate_recognized!(recognized, invalid)
        return if recognized.empty?

        return ALL.map(&:to_s) if recognized.include?('all')

        recognized
      end

      def self.selection(header_value)
        recognized, invalid = partition_names(header_value)
        validate_recognized!(recognized, invalid)

        if recognized.empty?
          { source: 'default', names: [] }
        elsif recognized.include?('all')
          { source: 'all', names: [] }
        else
          { source: 'explicit', names: recognized.uniq.sort }
        end
      end

      def self.partition_names(header_value)
        return [[], []] if header_value.blank?

        names = header_value.split(',').map { |name| name.strip.downcase }.reject(&:blank?)
        valid = ALL.map(&:to_s)
        invalid = (names - valid - ['all']).uniq

        [names - invalid, invalid]
      end
      private_class_method :partition_names

      def self.validate_recognized!(recognized, invalid)
        return unless invalid.any? && recognized.empty?

        raise ArgumentError,
          "Unknown toolsets: #{invalid.join(', ')}. Valid toolsets: #{ALL.map(&:to_s).join(', ')}"
      end
      private_class_method :validate_recognized!

      def self.defaults
        (DEFAULT + ALWAYS_ON).map(&:to_s)
      end
    end
  end
end
