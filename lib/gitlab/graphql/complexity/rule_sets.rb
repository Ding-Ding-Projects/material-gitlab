# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      module RuleSets
        UnknownRuleSetError = Class.new(ArgumentError)

        CURRENT = CurrentRuleSet.new

        # Today's rules without truncation, and no overrides. It isolates what keeping fractions
        # alone changes, so candidates can be compared with it.
        FRACTIONAL = RuleSet.new(name: 'fractional', version: 1)

        # Only shows how a rule set overrides a field. It is not a proposed rule.
        EXAMPLE = RuleSet.new(
          name: 'example',
          version: 1,
          field_costs: { 'Project.mergeRequests' => 10 }
        )

        # Today's connection rule with a quarter of the default multiplier, so a full page of 100
        # multiplies its cost by 1.25, not 2. See https://gitlab.com/gitlab-org/gitlab/-/work_items/639362.
        CONNECTIONS_FLATTER = RuleSet.new(
          name: 'connections_flatter', version: 1, connection_rule: ConnectionRules::Linear.new(0.0025)
        )

        # Logged next to today's score for every query. Bump its version, or point it at another
        # rule set, with every change to the rules, so each version can be compared with today's.
        SHADOW = CONNECTIONS_FLATTER

        def self.all
          [CURRENT, FRACTIONAL, EXAMPLE, CONNECTIONS_FLATTER]
        end

        # @raise [UnknownRuleSetError]
        def self.find(name)
          all.find { |rule_set| rule_set.name == name } ||
            raise(UnknownRuleSetError, "Unknown complexity rule set '#{name}'. Known: #{all.map(&:name).join(', ')}")
        end
      end
    end
  end
end
