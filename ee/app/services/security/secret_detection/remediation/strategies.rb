# frozen_string_literal: true

module Security
  module SecretDetection
    module Remediation
      # Registry of token kinds that can be remediated. To support a new kind, add a strategy class and
      # append it to the list.
      module Strategies
        def self.all
          [PersonalAccessToken].freeze
        end
      end
    end
  end
end
