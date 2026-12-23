# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::UsageDataMetrics, feature_category: :service_ping do
  describe '.uncached_data' do
    def build_uncached_data
      RSpec::Mocks.with_temporary_scope do
        allow_next_instance_of(Gitlab::Database::BatchCounter) do |batch_counter|
          allow(batch_counter).to receive(:transaction_open?).and_return(false)
        end

        allow_next_instance_of(Gitlab::Database::BatchAverageCounter) do |instance|
          allow(instance).to receive(:transaction_open?).and_return(false)
        end

        described_class.uncached_data
      end
    end

    let_it_be(:uncached_data) { build_uncached_data }

    around do |example|
      described_class.instance_variable_set(:@definitions, nil)
      example.run
      described_class.instance_variable_set(:@definitions, nil)
    end

    context 'with instrumentation_class' do
      it 'includes top level keys' do
        expect(uncached_data).to include(:license_sha256)
        expect(uncached_data).to include(:license_subscription_id)
      end

      it 'includes counts keys', :aggregate_failures do
        counts = uncached_data[:counts]

        expect(counts).to include(:saml_group_links)
        expect(counts).to include(:users_with_custom_roles)
        expect(counts).to include(:member_roles)
        expect(counts).to include(:enterprise_users)

        # maven dependency proxy
        expect(counts).to include(:projects_with_dependency_proxy_for_maven_packages)
        expect(counts).to include(:total_dependency_proxy_packages_maven_file_pulled_from_cache_monthly)
        expect(counts).to include(:total_dependency_proxy_packages_maven_file_pulled_from_external_monthly)
        expect(counts).to include(:total_dependency_proxy_packages_maven_file_pulled_from_cache_weekly)
        expect(counts).to include(:total_dependency_proxy_packages_maven_file_pulled_from_external_weekly)
        expect(counts).to include(:total_dependency_proxy_packages_maven_file_pulled_from_cache_all)
        expect(counts).to include(:total_dependency_proxy_packages_maven_file_pulled_from_external_all)
      end

      describe 'Redis_HLL_counters' do
        let(:metric_files_key_paths) do
          Gitlab::Usage::MetricDefinition
            .definitions
            .select do |_, v|
              (v.data_source == 'redis_hll' || v.data_source == 'internal_events') &&
                v.key_path.starts_with?('redis_hll_counters') &&
                v.available?
            end
            .keys
            .sort
        end

        let(:service_ping_key_paths) do
          parse_service_ping_keys(uncached_data)
            .flatten
            .select { |k| k.starts_with?('redis_hll_counters') }
            .sort
        end

        # Recursively traverse nested Hash of a generated Service Ping to return an Array of key paths
        # in the dotted format used in metric definition YAML files, e.g.: 'count.category.metric_name'
        def parse_service_ping_keys(object, key_path = [])
          if object.is_a?(Hash)
            object.each_with_object([]) do |(key, value), result|
              result.append parse_service_ping_keys(value, key_path + [key])
            end
          else
            key_path.join('.')
          end
        end

        it 'is included in the Usage Ping hash structure' do
          expect(metric_files_key_paths).to match_array(service_ping_key_paths)
        end
      end
    end
  end
end
