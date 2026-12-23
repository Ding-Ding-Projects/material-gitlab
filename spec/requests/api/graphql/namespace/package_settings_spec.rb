# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting namespace package settings in a namespace', feature_category: :package_registry do
  include GraphqlHelpers

  let_it_be(:package_settings) { create(:namespace_package_setting) }
  let_it_be(:namespace) { package_settings.namespace }
  let_it_be(:current_user) { namespace.owner }

  let(:package_settings_response) { graphql_data.dig('namespace', 'packageSettings') }
  let(:fields) { all_graphql_fields_for('PackageSettings') }

  let(:query) do
    graphql_query_for(
      'namespace',
      { 'fullPath' => namespace.full_path },
      query_graphql_field('package_settings', {}, fields)
    )
  end

  subject(:post_query) { post_graphql(query, current_user: current_user) }

  it_behaves_like 'a working graphql query' do
    before do
      post_query
    end

    it 'matches the JSON schema' do
      expect(package_settings_response).to match_schema('graphql/namespace/package_settings')
    end
  end

  context 'with a fine-grained personal access token' do
    let_it_be(:user) { create(:user, :with_namespace) }
    let_it_be(:group) { create(:group, owners: user) }
    let_it_be(:group_package_settings) { create(:namespace_package_setting, namespace: group) }
    let_it_be(:personal_package_settings) { create(:namespace_package_setting, namespace: user.namespace) }

    let(:boundary_object) { group }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    context 'when the namespace is a group' do
      let(:query) do
        graphql_query_for(:namespace, { fullPath: group.full_path },
          query_graphql_field(:package_settings, {}, 'mavenDuplicatesAllowed'))
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_namespace, :read_package_setting] do
        let(:skipped_data_path) { %i[namespace packageSettings mavenDuplicatesAllowed] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_namespace do
        let(:parent_data_path) { %i[namespace] }
        let(:field_data_path) { %i[namespace packageSettings] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field',
        [:read_namespace, :read_package] do
        let(:parent_data_path) { %i[namespace] }
        let(:field_data_path) { %i[namespace packageSettings] }
      end
    end

    context 'when the group is queried as a group' do
      let(:query) do
        graphql_query_for(:group, { fullPath: group.full_path },
          query_graphql_field(:package_settings, {}, 'mavenDuplicatesAllowed'))
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_group, :read_package_setting] do
        let(:skipped_data_path) { %i[group packageSettings mavenDuplicatesAllowed] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
        let(:parent_data_path) { %i[group] }
        let(:field_data_path) { %i[group packageSettings] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field',
        [:read_group, :read_package] do
        let(:parent_data_path) { %i[group] }
        let(:field_data_path) { %i[group packageSettings] }
      end
    end

    context 'when the namespace is a project namespace' do
      let_it_be(:project) { create(:project, group: group) }

      let(:boundary_object) { project }
      let(:query) do
        graphql_query_for(:namespace, { fullPath: project.full_path },
          query_graphql_field(:package_settings, {}, 'mavenDuplicatesAllowed'))
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_namespace, :read_package_setting] do
        let(:skipped_data_path) { %i[namespace packageSettings mavenDuplicatesAllowed] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_namespace do
        let(:parent_data_path) { %i[namespace] }
        let(:field_data_path) { %i[namespace packageSettings] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field',
        [:read_namespace, :read_package] do
        let(:parent_data_path) { %i[namespace] }
        let(:field_data_path) { %i[namespace packageSettings] }
      end
    end

    context 'when the namespace is a personal namespace' do
      let(:boundary_object) { :user }
      let(:query) do
        graphql_query_for(:namespace, { fullPath: user.namespace.full_path },
          query_graphql_field(:package_settings, {}, 'mavenDuplicatesAllowed'))
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_namespace, :read_package_setting] do
        let(:skipped_data_path) { %i[namespace packageSettings mavenDuplicatesAllowed] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_namespace do
        let(:parent_data_path) { %i[namespace] }
        let(:field_data_path) { %i[namespace packageSettings] }
      end

      it_behaves_like 'denying a granular token that only authorizes the parent of a field',
        [:read_namespace, :read_package] do
        let(:parent_data_path) { %i[namespace] }
        let(:field_data_path) { %i[namespace packageSettings] }
      end
    end
  end
end
