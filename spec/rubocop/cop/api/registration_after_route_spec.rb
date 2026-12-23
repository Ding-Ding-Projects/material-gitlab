# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/api/registration_after_route'

RSpec.describe RuboCop::Cop::API::RegistrationAfterRoute, feature_category: :api do
  def msg(method)
    format(
      '`%<method>s` is registered after a route in this scope. ' \
        'From Grape 4.0 it no longer applies to that route. Move it above the first route. ' \
        'For more details, see https://github.com/ruby-grape/grape/blob/master/UPGRADING.md',
      method: method
    )
  end

  context 'when registrations come before routes' do
    it 'does not add an offense' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          before { authenticate! }
          helpers do
            def foo; end
          end
          use ::API::Middleware
          rescue_from StandardError

          resource :things do
            before { authenticate! }

            get { present 1 }
          end
        end
      RUBY
    end
  end

  context 'when a registration comes after a route' do
    [
      ['before', 'before { authenticate! }', '^^^^^^'],
      ['after', 'after { cleanup }', '^^^^^'],
      ['before_validation', 'before_validation { check }', '^^^^^^^^^^^^^^^^^'],
      ['after_validation', 'after_validation { check }', '^^^^^^^^^^^^^^^^'],
      ['use', 'use ::API::Middleware', '^^^^^^^^^^^^^^^^^^^^^'],
      ['rescue_from', 'rescue_from StandardError', '^^^^^^^^^^^^^^^^^^^^^^^^^']
    ].each do |method, code, marker|
      it "adds an offense for `#{method}`" do
        expect_offense(<<~RUBY)
          class MyClass < ::API::Base
            get 'things' do
              present 1
            end

            #{code}
            #{marker} #{msg(method)}
          end
        RUBY
      end
    end

    it 'adds an offense for a `helpers do` block' do
      expect_offense(<<~RUBY)
        class MyClass < ::API::Base
          get 'things' do
            present 1
          end

          helpers do
          ^^^^^^^ #{msg('helpers')}
            def foo; end
          end
        end
      RUBY
    end

    it 'adds an offense when other statements sit between the route and the registration' do
      expect_offense(<<~RUBY)
        class MyClass < ::API::Base
          get { present 1 }

          LIMIT = 10

          before { authenticate! }
          ^^^^^^ #{msg('before')}
        end
      RUBY
    end

    it 'adds an offense after a `mount`' do
      expect_offense(<<~RUBY)
        class MyClass < ::API::Base
          mount ::API::Other

          before { authenticate! }
          ^^^^^^ #{msg('before')}
        end
      RUBY
    end

    %w[post put patch delete head options].each do |verb|
      it "treats `#{verb}` as a route" do
        expect_offense(<<~RUBY)
          class MyClass < ::API::Base
            #{verb} 'things' do
              present 1
            end

            before { authenticate! }
            ^^^^^^ #{msg('before')}
          end
        RUBY
      end
    end

    %w[group namespace resource resources segment route_param version].each do |scope|
      it "adds an offense inside a `#{scope}` block" do
        expect_offense(<<~RUBY)
          class MyClass < ::API::Base
            #{scope} :things do
              get { present 1 }

              before { authenticate! }
              ^^^^^^ #{msg('before')}
            end
          end
        RUBY
      end
    end

    it 'adds an offense for a route with a nil-receiver `route` call' do
      expect_offense(<<~RUBY)
        class MyClass < ::API::Base
          route [:get, :post], 'things' do
            present 1
          end

          before { authenticate! }
          ^^^^^^ #{msg('before')}
        end
      RUBY
    end
  end

  context 'when the nested namespace has its own registration' do
    it 'does not add an offense for a registration at the top of a nested namespace after parent routes' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          get { present 1 }

          resource :things do
            before { authenticate! }

            get { present 2 }
          end
        end
      RUBY
    end

    it 'does not add an offense in the parent scope after nested blocks that contain routes' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          version 'v3' do
            get { present 1 }
          end

          resource :things do
            segment ':id' do
              get { present 1 }
            end

            route_param :id do
              mount ::API::Other
            end

            before { authenticate! }
          end

          helpers do
            def foo; end
          end
        end
      RUBY
    end
  end

  context 'when `use` is a param set or nested in another block' do
    it 'does not add an offense for `use :pagination`' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          get 'things' do
            present 1
          end

          use :pagination
        end
      RUBY
    end

    it 'does not add an offense for `use` without arguments' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          get 'things' do
            present 1
          end

          use
        end
      RUBY
    end

    it 'does not add an offense inside `params`' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          get 'things' do
            present 1
          end

          params do
            use :pagination
          end
        end
      RUBY
    end

    it 'does not add an offense inside a `helpers` block that defines param sets' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          helpers do
            params :x do
              use :y
            end
          end

          get 'things' do
            present 1
          end
        end
      RUBY
    end
  end

  context 'when there are no routes' do
    it 'does not add an offense' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          helpers do
            def foo; end
          end
          before { authenticate! }
        end
      RUBY
    end

    it 'does not add an offense for a `version` call without a block' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          version 'v4', using: :path
          before { authenticate! }
        end
      RUBY
    end

    it 'does not add an offense for an empty class' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
        end
      RUBY
    end
  end

  context 'with an `included` block' do
    it 'adds an offense for a registration after a route' do
      expect_offense(<<~RUBY)
        module MyConcern
          extend ActiveSupport::Concern

          included do
            get { present 1 }

            helpers do
            ^^^^^^^ #{msg('helpers')}
              def foo; end
            end
          end
        end
      RUBY
    end

    it 'does not add an offense for a route-less `included` block' do
      expect_no_offenses(<<~RUBY)
        module MyConcern
          extend ActiveSupport::Concern

          included do
            helpers do
              def foo; end
            end
          end
        end
      RUBY
    end
  end

  context 'with a `prepended` block' do
    it 'adds an offense for a registration after a route' do
      expect_offense(<<~RUBY)
        module EE::API::Things
          extend ActiveSupport::Concern

          prepended do
            get { present 1 }

            helpers do
            ^^^^^^^ #{msg('helpers')}
              def foo; end
            end
          end
        end
      RUBY
    end

    it 'does not add an offense when registrations come before routes' do
      expect_no_offenses(<<~RUBY)
        module EE::API::Things
          extend ActiveSupport::Concern

          prepended do
            helpers do
              def foo; end
            end

            get { present 1 }
          end
        end
      RUBY
    end
  end

  context 'with `prepend_mod`' do
    it 'does not add an offense for `prepend_mod_with` after routes' do
      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          get { present 1 }
        end

        API::MyClass.prepend_mod_with('API::MyClass')
      RUBY

      expect_no_offenses(<<~RUBY)
        class MyClass < ::API::Base
          get { present 1 }

          prepend_mod_with('API::MyClass')
          prepend_mod
        end
      RUBY
    end
  end

  context 'with numbered-parameter and `it` blocks' do
    it 'does not crash and flags a registration after a route' do
      expect_offense(<<~RUBY)
        class MyClass < ::API::Base
          resource :things do
            get { present _1 }

            before { authenticate! }
            ^^^^^^ #{msg('before')}
          end

          namespace :other do
            get { present it }
            after { cleanup }
            ^^^^^ #{msg('after')}
          end
        end
      RUBY
    end

    it 'handles numbered-parameter and `it` scope blocks' do
      expect_offense(<<~RUBY)
        class MyClass < ::API::Base
          resource :things do
            _1.foo
            get { present 1 }
            before { authenticate! }
            ^^^^^^ #{msg('before')}
          end

          resource :others do
            it.foo
            get { present 1 }
            before { authenticate! }
            ^^^^^^ #{msg('before')}
          end
        end
      RUBY
    end
  end
end
