# frozen_string_literal: true

module Resolvers
  module Namespaces
    class MilestonesResolver < ::Resolvers::MilestonesResolver
      include ::API::Concerns::Milestones::GroupProjectParams

      argument :include_ancestors, GraphQL::Types::Boolean,
        required: false,
        description: 'Include milestones from all parent groups.'
      argument :include_descendants, GraphQL::Types::Boolean,
        required: false,
        description: 'Include milestones from all subgroups and subprojects. Ignored for project namespaces.'

      type Types::MilestoneType.connection_type, null: true

      def ready?(**args)
        return false if object.is_a?(::Namespaces::UserNamespace)

        super
      end

      private

      def parent
        object.is_a?(::Namespaces::ProjectNamespace) ? object.project : object
      end

      def parent_id_parameters(args)
        resource = parent
        return group_finder_params(resource, args) if resource.is_a?(::Group)

        project_finder_params(resource, args)
      end

      def preloads
        super.merge({ subgroup_milestone: :group })
      end
    end
  end
end
