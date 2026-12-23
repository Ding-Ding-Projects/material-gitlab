# frozen_string_literal: true

module Packages
  module Policies
    class ProjectPolicy < BasePolicy
      delegate { @subject.project }

      condition(:packages_enabled_for_everyone, scope: :subject) do
        @subject.project_feature&.package_registry_open_to_everyone?
      end

      rule { packages_enabled_for_everyone }.policy do
        enable :read_package
      end
    end
  end
end
