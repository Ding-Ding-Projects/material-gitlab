# frozen_string_literal: true

module Ai
  module DapFactory
    # A flow of the factory definition is its foundational flow once the instance registers one, and until then the
    # AI Catalog flow that the definition names, in one of its projects, such as Triage and Relay (ADR 002, #643802).
    class FlowResolver
      MAX_NAMED_ITEMS = 10

      def initialize(project)
        @project = project
      end

      # @note Several items can match one flow, for example a foundational flow in each organization, so the
      #   project's enabled consumers are searched across all of them, and the first that can run wins. A consumer
      #   blocked by the project's settings or its add-ons is skipped.
      def consumers(flows)
        selectors = flows.uniq.index_with { |flow| selector_for(flow) }.compact
        items_by_id = find_items(selectors.values)
        return {} if items_by_id.empty?

        usable = usable_consumers_by_item_id(items_by_id)
        item_ids_by_reference = foundational_item_ids_by_reference(items_by_id)

        selectors.transform_values do |selector|
          item_ids = matching_item_ids(selector, items_by_id, item_ids_by_reference)
          usable.values_at(*item_ids).compact.min_by(&:id)
        end.compact
      end

      def consumer_ids(flows)
        consumers(flows).transform_values(&:id)
      end

      private

      attr_reader :project

      def selector_for(flow)
        case flow
        when Integer then { ids: [flow], references: [] }
        when String then { ids: [], references: [flow] }
        when ::Gitlab::Ai::DapFactory::Definition::Flow then definition_flow_selector(flow)
        else raise ArgumentError, "#{flow.inspect} is not a flow"
        end
      end

      def definition_flow_selector(flow)
        if flow.foundational &&
            ::Ai::Catalog::FoundationalFlow.find_by_reference(flow.foundational) # rubocop:disable Gitlab/Ai/AvoidFoundationalFlowStringLookup -- the reference is data from the factory definition
          return { ids: [], references: [flow.foundational] }
        end

        return unless flow.catalog_projects

        owners = ::Project.where_full_path_in(flow.catalog_projects, preload_routes: false)

        # Read first, so the database does not check every consumer of a busy project against the items.
        ids = items.for_project(owners).with_item_type(::Ai::Catalog::Item::FLOW_TYPE).with_name(flow.catalog_name)
          .select(:id).first(MAX_NAMED_ITEMS).map(&:id)
        { ids: ids, references: [] }
      end

      def find_items(selectors)
        ids = selectors.flat_map { |selector| selector[:ids] }.uniq
        references = selectors.flat_map { |selector| selector[:references] }.uniq
        return {} if ids.empty? && references.empty?

        items.id_in(ids).or(items.with_foundational_flow_reference(references)).index_by(&:id)
      end

      def foundational_item_ids_by_reference(items_by_id)
        items_by_id.values.select(&:foundational_flow_reference)
          .group_by { |item| canonical_reference(item.foundational_flow_reference) }
          .transform_values { |items| items.map(&:id) }
      end

      def matching_item_ids(selector, items_by_id, item_ids_by_reference)
        selector[:ids].select { |id| items_by_id.key?(id) } +
          selector[:references].flat_map { |reference| item_ids_by_reference.fetch(canonical_reference(reference), []) }
      end

      def canonical_reference(reference)
        ::Ai::Catalog::FoundationalFlow.canonical_reference(reference)
      end

      # @note An item has at most one consumer per project, so the limit bounds the query without cutting any off.
      def usable_consumers_by_item_id(items_by_id)
        found = enabled_consumers.for_item(items_by_id.keys).order_by_id_asc.with_items.limit(items_by_id.size).to_a
        ::Ai::Catalog::Preloaders::ItemConsumerPolicyPreloader.new(found).execute

        found.select { |consumer| usable?(consumer) }.index_by(&:ai_catalog_item_id)
      end

      def usable?(consumer)
        !consumer.blocked_by_settings_for?(project) && !consumer.third_party_flow_blocked_for?(project) &&
          !consumer.beta_flow_blocked_for?(project)
      end

      def enabled_consumers
        ::Ai::Catalog::ItemConsumer.for_projects(project).by_enabled(true)
      end

      def items
        ::Ai::Catalog::Item.not_deleted
      end
    end
  end
end
