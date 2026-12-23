# frozen_string_literal: true

module Gitlab
  module Mcp
    module IdTypeArgument
      ID_KEY = /(?:\A|_)i?id\z/
      DIGITS = /\A\d+\z/

      class << self
        def normalize!(tool, arguments, _current_user = nil)
          return [] unless arguments.respond_to?(:each_pair)
          return [] unless arguments.keys.any? { |key| key.to_s.match?(ID_KEY) }

          properties = schema_properties(tool)
          rewrites = []

          arguments.each_pair do |key, value|
            rewrite = rewrite_for(key.to_s, value, properties[key.to_s])
            next unless rewrite

            arguments[key] = rewrite.fetch(:value)
            rewrites << rewrite.fetch(:label)
          end

          rewrites
        end

        private

        def rewrite_for(key, value, property)
          return unless key.match?(ID_KEY)
          return unless property.is_a?(Hash)

          property = property.with_indifferent_access
          type = schema_type(property)
          return integer_to_string(key, value, property) if type == 'string'
          return string_to_integer(key, value) if type == 'integer'

          nil
        end

        def integer_to_string(key, value, property)
          return unless value.is_a?(Integer) && value > 0
          return unless string_accepts_value?(property, value.to_s)

          { value: value.to_s, label: "#{key}:integer->string" }
        end

        def string_to_integer(key, value)
          return unless value.is_a?(String) && value.match?(DIGITS) && value.to_i > 0

          { value: value.to_i, label: "#{key}:string->integer" }
        end

        def schema_type(property)
          type = property[:type]
          type if type.is_a?(String)
        end

        def string_accepts_value?(property, string_value)
          enum = property[:enum]
          return false if enum.is_a?(Array) && enum.exclude?(string_value)

          pattern = property[:pattern]
          return true if pattern.nil?

          Regexp.new(pattern.to_s).match?(string_value)
        end

        def schema_properties(tool)
          properties = tool.input_schema.to_h.with_indifferent_access[:properties]
          return {} if properties.nil?

          properties
        end
      end
    end
  end
end
