# frozen_string_literal: true

module RuboCop
  module Cop
    module API
      # Checks that Grape registrations come before the routes they apply to.
      #
      # From Grape 4.0, a `helpers`, `before`, `after`, `before_validation`,
      # `after_validation`, `use` (middleware) or `rescue_from` registration placed
      # after a route or `mount` in the same scope no longer applies to that route.
      # Nothing fails at boot, so for example a `before { authenticate! }` filter
      # is skipped silently.
      #
      # https://github.com/ruby-grape/grape/blob/master/UPGRADING.md
      #
      # The cop checks the direct statements of each class body, of each `namespace`-like
      # block (`group`, `namespace`, `resource`, `resources`, `segment`, `route_param`,
      # `version`) and of each `included` or `prepended` block. Routes inside a nested
      # namespace do not count: Grape still applies a later registration in the parent to them.
      # `use :pagination` is a Grape param set, not middleware, so only `use` with a constant is checked.
      # `prepend_mod` and `prepend_mod_with` are not checked.
      #
      # The cop works on one file at a time. It cannot see routes added by
      # `include SomeConcern`, or helpers registered in the `included` block of a
      # concern that is included after the routes. It also does not look for routes inside
      # loops (`each`) or conditionals (`if`), so a registration placed after such a
      # block is not flagged.
      #
      # `prepend_mod_with` runs after all CE routes exist, so `helpers` in an EE `prepended`
      # block register at the top level of the CE class. They reach CE routes inside a nested
      # namespace, but not CE routes declared directly in the class body. Moving `helpers` above
      # the EE routes does not change that. Helper overrides that such CE routes call need another
      # mechanism, for example a CE helper that calls an overridable module method.
      #
      # @example
      #
      #   # bad
      #   resource :things do
      #     get { present things }
      #
      #     before { authenticate! }
      #
      #     helpers do
      #       def things
      #         Thing.all
      #       end
      #     end
      #   end
      #
      #   # good
      #   resource :things do
      #     before { authenticate! }
      #
      #     helpers do
      #       def things
      #         Thing.all
      #       end
      #     end
      #
      #     get { present things }
      #   end
      class RegistrationAfterRoute < RuboCop::Cop::Base
        MSG = '`%<method>s` is registered after a route in this scope. ' \
          'From Grape 4.0 it no longer applies to that route. Move it above the first route. ' \
          'For more details, see https://github.com/ruby-grape/grape/blob/master/UPGRADING.md'

        SCOPE_METHODS = %i[group namespace resource resources segment route_param version included prepended].freeze
        REGISTRATION_METHODS = %i[helpers before after before_validation after_validation use rescue_from].freeze
        ROUTE_METHODS = %i[get post put patch delete head options route mount].freeze

        def on_class(node)
          check_scope(node.body)
        end

        def on_block(node)
          return unless scope?(node)

          check_scope(node.body)
        end

        alias_method :on_numblock, :on_block
        alias_method :on_itblock, :on_block

        private

        def check_scope(body)
          route_seen = false

          statements(body).each do |statement|
            call = call_node(statement)
            next unless call

            add_offense(call, message: format(MSG, method: call.method_name)) if route_seen && registration?(call)

            route_seen ||= route?(call)
          end
        end

        def statements(body)
          return [] unless body

          body.begin_type? ? body.children : [body]
        end

        def call_node(statement)
          return statement.send_node if statement.any_block_type?

          statement if statement.call_type?
        end

        def scope?(node)
          node.any_block_type? && node.receiver.nil? && SCOPE_METHODS.include?(node.method_name)
        end

        def route?(call)
          call.receiver.nil? && ROUTE_METHODS.include?(call.method_name) &&
            (call.arguments? || call.block_literal?)
        end

        def registration?(call)
          return false unless call.receiver.nil? && REGISTRATION_METHODS.include?(call.method_name)
          return call.first_argument&.const_type? || false if call.method?(:use)

          true
        end
      end
    end
  end
end
