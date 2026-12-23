# frozen_string_literal: true

module Security
  module InventoryFilters
    class ProjectsFinderService
      include ::Gitlab::Pagination::GraphqlKeysetPagination

      CAPPED_COUNT_LIMIT = 1_000

      def initialize(namespace:, params: {})
        @namespace = namespace
        @params = params
      end

      def execute
        scope = build_filtered_scope
        result = paginate_with_keyset(scope)
        project_ids = result[:records].map(&:project_id)

        {
          ids: project_ids,
          page_info: result[:page_info],
          count: -> { scope.unordered.limit(CAPPED_COUNT_LIMIT + 1).count }
        }
      end

      private

      attr_reader :namespace, :params

      def base_scope
        Security::InventoryFilter
          .unarchived
          .select(:traversal_ids, :project_id)
      end

      def build_filtered_scope
        return scan_profile_scope if params[:security_scan_profile_id].present? && params[:sort_by].blank?

        scope = base_scope
        scope = filter_by_subgroups(scope)
        scope = apply_inventory_filters(scope)
        scope = filter_by_scan_profile(scope)
        scope = apply_sort(scope)
        filter_by_search(scope)
      end

      def scan_profile_scope
        profile_id = resolve_scan_profile_id(params[:security_scan_profile_id])
        return Security::ScanProfileProject.none unless profile_id

        inventory = Security::InventoryFilter.unarchived.for_scan_profile_link
        inventory = apply_inventory_filters(inventory)
        inventory = filter_by_search(inventory)

        links = Security::ScanProfileProject.for_scan_profiles(profile_id).unarchived
        links = filter_by_subgroups(links)

        links.where_exists(inventory).select(:traversal_ids, :project_id).order_by_traversal_and_project
      end

      def apply_inventory_filters(scope)
        scope = filter_by_vulnerability_counts(scope)
        scope = filter_by_analyzers_statuses(scope)
        scope = filter_by_security_attributes(scope)
        scope = filter_by_aggregate_booleans(scope)
        scope = filter_by_triage_trigger(scope)
        filter_by_triage_coverage(scope)
      end

      def apply_sort(scope)
        analyzer = params[:sort_by]&.to_sym
        unless Security::InventoryFilter::SORTABLE_ANALYZER_COLUMNS.include?(analyzer)
          return scope.order_by_traversal_and_project
        end

        scope.order_by_analyzer_status(analyzer)
      end

      def filter_by_subgroups(scope)
        return scope.within(namespace.traversal_ids) if params[:include_subgroups]

        scope.by_traversal_ids(namespace.traversal_ids)
      end

      def filter_by_vulnerability_counts(scope)
        return scope unless params[:vulnerability_count_filters].present?

        params[:vulnerability_count_filters].each do |filter|
          scope = scope.by_severity_count(filter[:severity], filter[:operator], filter[:count])
        end

        scope
      end

      def filter_by_analyzers_statuses(scope)
        return scope unless params[:security_analyzer_filters].present?

        params[:security_analyzer_filters].each do |filter|
          scope = scope.by_analyzer_status(filter[:analyzer_type], filter[:status])
        end

        scope
      end

      def filter_by_security_attributes(scope)
        return scope unless params[:attribute_filters].present?

        is_one_of_filters = []
        is_not_one_of_filters = []

        params[:attribute_filters].each do |filter|
          next if filter[:attributes].blank?

          if filter[:operator] == 'is_one_of'
            is_one_of_filters << filter[:attributes]
          elsif filter[:operator] == 'is_not_one_of'
            is_not_one_of_filters << filter[:attributes]
          end
        end

        scope.by_security_attributes(is_one_of_filters, is_not_one_of_filters)
      end

      def filter_by_aggregate_booleans(scope)
        scope = scope.by_has_scanners(params[:has_scanners]) unless params[:has_scanners].nil?
        scope = scope.by_has_stale(params[:has_stale]) unless params[:has_stale].nil?
        unless params[:has_failed_or_warning].nil?
          scope = scope.by_has_failed_or_warning(params[:has_failed_or_warning])
        end

        scope
      end

      def filter_by_triage_trigger(scope)
        return scope unless params[:trigger_type].present?

        scope.by_triage_trigger(params[:trigger_type])
      end

      def filter_by_triage_coverage(scope)
        return scope if params[:has_triage_coverage].nil?

        scope.by_has_triage_coverage(params[:has_triage_coverage])
      end

      def filter_by_scan_profile(scope)
        return scope unless params[:security_scan_profile_id].present?

        profile_id = resolve_scan_profile_id(params[:security_scan_profile_id])
        return scope.none unless profile_id

        scope.by_scan_profile_id(profile_id)
      end

      def resolve_scan_profile_id(identifier)
        model_id = identifier.respond_to?(:model_id) ? identifier.model_id : identifier.to_s
        root_namespace = namespace.root_ancestor

        if ::Security::DefaultScanProfiles.virtual_identifier?(model_id)
          default_profile = ::Security::DefaultScanProfiles.find_by_preset_key(model_id)
          return unless default_profile

          ::Security::ScanProfile
            .not_deleted
            .by_namespace(root_namespace)
            .by_type(default_profile.scan_type)
            .by_name(default_profile.name)
            .by_gitlab_recommended
            .pick(:id)
        else
          ::Security::ScanProfile.not_deleted.by_namespace(root_namespace).id_in(model_id).pick(:id)
        end
      end

      def filter_by_search(scope)
        return scope unless params[:search].present?

        scope.search(params[:search])
      end
    end
  end
end
