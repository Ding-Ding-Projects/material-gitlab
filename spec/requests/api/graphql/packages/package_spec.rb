# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'package details', feature_category: :package_registry do
  include GraphqlHelpers

  let_it_be_with_reload(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, group: group) }
  let_it_be_with_reload(:composer_package) { create(:composer_package_sti, :last_downloaded_at, project: project) }
  let_it_be(:user) { create(:user) }
  let_it_be(:composer_json) { { name: 'name', type: 'type', license: 'license', version: 1 } }
  let_it_be(:composer_metadatum) do
    # we are forced to manually create the metadatum, without using the factory to force the sha to be a string
    # and avoid an error where gitaly can't find the repository
    create(:composer_metadatum, package: composer_package, target_sha: 'foo_sha', composer_json: composer_json)
  end

  let(:depth) { 3 }
  let(:excluded) do
    %w[metadata apiFuzzingCiConfiguration pipeline packageFiles
      runners inboundAllowlistCount groupsAllowlistCount mergeTrains ciJobTokenAuthLogs
      groupAllowlistAutopopulatedIds inboundAllowlistAutopopulatedIds]
  end

  let(:metadata) { query_graphql_fragment('ComposerMetadata') }
  let(:package_files) { all_graphql_fields_for('PackageFile') }
  let(:package_global_id) { global_id_of(composer_package) }
  let(:package_details) { graphql_data_at(:package) }

  let(:query) do
    graphql_query_for(:package, { id: package_global_id }, <<~FIELDS)
    #{all_graphql_fields_for('PackageDetailsType', max_depth: depth, excluded: excluded)}
    metadata {
      #{metadata}
    }
    packageFiles {
      nodes {
        #{package_files}
      }
    }
    FIELDS
  end

  subject(:post_query) { post_graphql(query, current_user: user) }

  context 'when allow_guest_plus_roles_to_pull_packages is disabled' do
    before do
      stub_feature_flags(allow_guest_plus_roles_to_pull_packages: false)
    end

    context 'with unauthorized user' do
      before_all do
        project.add_guest(user)
      end

      before do
        project.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
      end

      it 'returns no packages' do
        post_query

        expect(graphql_data_at(:package)).to be_nil
      end

      context 'with access to package registry for everyone' do
        before do
          project.project_feature.update!(package_registry_access_level: ProjectFeature::PUBLIC)
          post_query
        end

        it_behaves_like 'a working graphql query' do
          it 'matches the JSON schema' do
            expect(package_details).to match_schema('graphql/packages/package_details')
          end
        end

        it '`public_package` returns true' do
          expect(graphql_data_at(:package, :public_package)).to be(true)
        end
      end
    end
  end

  context 'when project is public' do
    let_it_be(:public_project) { create(:project, :public, group: group) }
    let_it_be(:composer_package) { create(:composer_package_sti, project: public_project) }
    let(:package_global_id) { global_id_of(composer_package) }

    before do
      post_query
    end

    it_behaves_like 'a working graphql query' do
      before do
        post_query
      end

      it 'matches the JSON schema' do
        expect(package_details).to match_schema('graphql/packages/package_details')
      end
    end

    it '`public_package` returns true' do
      expect(graphql_data_at(:package, :public_package)).to be(true)
    end
  end

  context 'with authorized user' do
    before_all do
      project.add_developer(user)
    end

    it_behaves_like 'a working graphql query' do
      before do
        post_query
      end

      it 'matches the JSON schema' do
        expect(package_details).to match_schema('graphql/packages/package_details')
      end
    end

    it 'returns Composer dependency links without querying NuGet metadata' do
      link = create(:packages_dependency_link, package: composer_package)
      fields = 'dependencyLinks { nodes { id metadata { __typename } } }'
      query = graphql_query_for(:package, { id: package_global_id }, fields)

      expect do
        post_graphql(query, current_user: user)
      end.not_to exceed_all_query_limit(0).for_query(/packages_nuget_dependency_link_metadata/)

      expect(graphql_data_at(:package, :dependency_links, :nodes)).to contain_exactly(
        { 'id' => global_id_of(link).to_s, 'metadata' => nil }
      )
    end

    context 'with package without last_downloaded_at' do
      before do
        composer_package.update!(last_downloaded_at: nil)
        post_query
      end

      it 'matches the JSON schema' do
        expect(package_details).to match_schema('graphql/packages/package_details')
      end
    end

    context 'with package files pending destruction' do
      let_it_be(:package_file) { create(:package_file, package: composer_package) }
      let_it_be(:package_file_pending_destruction) do
        create(:package_file, :pending_destruction, package: composer_package)
      end

      let(:package_file_ids) { graphql_data_at(:package, :package_files, :nodes).pluck("id") }

      it 'does not return them' do
        post_query

        expect(package_file_ids).to contain_exactly(package_file.to_global_id.to_s)
      end
    end

    context 'with a batched query' do
      let_it_be(:conan_package) { create(:conan_package, without_package_files: true, project: project) }

      let(:batch_query) do
        <<~QUERY
        {
          a: package(id: "#{global_id_of(composer_package)}") { name }
          b: package(id: "#{global_id_of(conan_package)}") { name }
        }
        QUERY
      end

      let(:a_packages_names) { graphql_data_at(:a, :packages, :nodes, :name) }

      it 'returns an error for the second package and data for the first' do
        post_graphql(batch_query, current_user: user)

        expect(graphql_data_at(:a, :name)).to eq(composer_package.name)

        expect_graphql_errors_to_include [/"package" field can be requested only for 1 Query\(s\) at a time./]
        expect(graphql_data_at(:b)).to be_nil
      end
    end

    context 'with versions field', :aggregate_failures do
      let_it_be(:composer_package2) { create(:composer_package_sti, project: project, name: composer_package.name) }
      let_it_be(:composer_package3) do
        create(:composer_package_sti, :error, project: project, name: composer_package.name)
      end

      let_it_be(:pending_destruction) do
        create(:composer_package_sti, :pending_destruction, project: project, name: composer_package.name)
      end

      def run_query
        versions_nodes = <<~QUERY
        nodes { id }
        QUERY

        query = graphql_query_for(
          :package, { id: package_global_id }, query_graphql_field("versions", {}, versions_nodes)
        )
        post_graphql(query, current_user: user)
      end

      it 'returns other versions' do
        run_query
        versions_ids = graphql_data.dig('package', 'versions', 'nodes').pluck('id')
        expected_ids = [composer_package2, composer_package3].map(&:to_gid).map(&:to_s)

        expect(versions_ids).to match_array(expected_ids)
      end
    end

    context 'with pipelines field', :aggregate_failures do
      let(:pipelines) { create_list(:ci_pipeline, 6, project: project) }
      let(:pipeline_gids) { pipelines.sort_by(&:id).map(&:to_gid).map(&:to_s).reverse }

      before do
        pipelines.each do |pipeline|
          create(:package_build_info, package: composer_package, pipeline: pipeline)
        end
      end

      def run_query(args)
        pipelines_nodes = <<~QUERY
        nodes {
          id
        }
        pageInfo {
          startCursor
          endCursor
        }
        QUERY

        query = graphql_query_for(
          :package, { id: package_global_id }, query_graphql_field("pipelines", args, pipelines_nodes)
        )
        post_graphql(query, current_user: user)
      end

      it 'loads the second page with pagination first correctly' do
        run_query(first: 2)
        pipeline_ids = graphql_data.dig('package', 'pipelines', 'nodes').pluck('id')

        expect(pipeline_ids).to eq(pipeline_gids[0..1])

        cursor = graphql_data.dig('package', 'pipelines', 'pageInfo', 'endCursor')

        run_query(first: 2, after: cursor)

        pipeline_ids = graphql_data.dig('package', 'pipelines', 'nodes').pluck('id')

        expect(pipeline_ids).to eq(pipeline_gids[2..3])
      end

      it 'loads the second page with pagination last correctly' do
        run_query(last: 2)
        pipeline_ids = graphql_data.dig('package', 'pipelines', 'nodes').pluck('id')

        expect(pipeline_ids).to eq(pipeline_gids[4..5])

        cursor = graphql_data.dig('package', 'pipelines', 'pageInfo', 'startCursor')

        run_query(last: 2, before: cursor)

        pipeline_ids = graphql_data.dig('package', 'pipelines', 'nodes').pluck('id')

        expect(pipeline_ids).to eq(pipeline_gids[2..3])
      end
    end

    context 'with package managers paths' do
      before do
        post_query
      end

      it 'returns npm_url correctly' do
        expect(graphql_data_at(:package, :npm_url)).to eq("http://localhost/api/v4/projects/#{project.id}/packages/npm")
      end

      it 'returns maven_url correctly' do
        expect(graphql_data_at(:package, :maven_url)).to eq("http://localhost/api/v4/projects/#{project.id}/packages/maven")
      end

      it 'returns conan_url correctly' do
        expect(graphql_data_at(:package, :conan_url)).to eq("http://localhost/api/v4/projects/#{project.id}/packages/conan")
      end

      it 'returns nuget_url correctly' do
        expect(graphql_data_at(:package, :nuget_url)).to eq("http://localhost/api/v4/projects/#{project.id}/packages/nuget/index.json")
      end

      it 'returns pypi_url correctly' do
        expect(graphql_data_at(:package, :pypi_url)).to eq("http://gitlab-ci-token:<your_personal_token>@localhost/api/v4/projects/#{project.id}/packages/pypi/simple")
      end

      it 'returns pypi_setup_url correctly' do
        expect(graphql_data_at(:package, :pypi_setup_url)).to eq("http://localhost/api/v4/projects/#{project.id}/packages/pypi")
      end

      it 'returns composer_url correctly' do
        expect(graphql_data_at(:package, :composer_url)).to eq("http://localhost/api/v4/group/#{group.id}/-/packages/composer/packages.json")
      end

      it 'returns composer_config_repository_url correctly' do
        expect(graphql_data_at(:package, :composer_config_repository_url)).to eq("localhost/#{group.id}")
      end

      context 'with access to package registry for everyone' do
        before do
          project.project_feature.update!(package_registry_access_level: ProjectFeature::PUBLIC)
          post_query
        end

        it 'returns pypi_url correctly' do
          expect(graphql_data_at(:package, :pypi_url)).to eq("http://gitlab-ci-token:<your_personal_token>@localhost/api/v4/projects/#{project.id}/packages/pypi/simple")
        end
      end

      context 'when project is public' do
        let_it_be(:public_project) { create(:project, :public, group: group) }
        let_it_be(:composer_package) { create(:composer_package_sti, project: public_project) }
        let(:package_global_id) { global_id_of(composer_package) }

        before do
          post_query
        end

        it 'returns pypi_url correctly' do
          expect(graphql_data_at(:package, :pypi_url)).to eq("http://localhost/api/v4/projects/#{public_project.id}/packages/pypi/simple")
        end
      end
    end

    context 'with web_path' do
      shared_examples 'return web_path correctly' do
        it 'returns web_path correctly' do
          expect(graphql_data_at(:package, :_links, :web_path))
            .to eq("/#{project.full_path}/-/packages/#{composer_package.id}")
        end
      end

      context 'with status default' do
        before do
          post_query
        end

        it_behaves_like 'return web_path correctly'

        context 'with terraform module' do
          let_it_be(:terraform_package) do
            create(:terraform_module_package, without_package_files: true, project: project)
          end

          let(:package_global_id) { global_id_of(terraform_package) }

          it 'returns web_path correctly' do
            expect(graphql_data_at(:package, :_links, :web_path))
              .to eq("/#{project.full_path}/-/terraform_module_registry/#{terraform_package.id}")
          end
        end
      end

      context 'with status deprecated' do
        before do
          composer_package.deprecated!

          post_query
        end

        it_behaves_like 'return web_path correctly'
      end
    end

    context 'with public_package' do
      context 'when project is private' do
        let_it_be_with_reload(:private_project) { create(:project, :private, group: group) }
        let_it_be(:composer_package) { create(:composer_package_sti, project: private_project) }
        let(:package_global_id) { global_id_of(composer_package) }

        before_all do
          private_project.add_developer(user)
        end

        it 'returns false' do
          post_query

          expect(graphql_data_at(:package, :public_package)).to be(false)
        end

        context 'with access to package registry for everyone' do
          before do
            private_project.project_feature.update!(package_registry_access_level: ProjectFeature::PUBLIC)
            post_query
          end

          it 'returns true' do
            expect(graphql_data_at(:package, :public_package)).to be(true)
          end
        end
      end

      context 'when project is public' do
        let_it_be(:public_project) { create(:project, :public, group: group) }
        let_it_be(:composer_package) { create(:composer_package_sti, project: public_project) }
        let(:package_global_id) { global_id_of(composer_package) }

        before do
          post_query
        end

        it 'returns true' do
          expect(graphql_data_at(:package, :public_package)).to be(true)
        end
      end
    end

    context 'with package that has no default status' do
      before do
        composer_package.update!(status: :error)
        post_query
      end

      it "does not return package's details" do
        expect(package_details).to be_nil
      end
    end
  end

  context 'with a fine-grained personal access token' do
    let_it_be(:maintainer) { create(:user, maintainer_of: project) }
    let_it_be(:package_tag) { create(:packages_tag, package: composer_package) }
    let_it_be(:package_file) { create(:package_file, package: composer_package) }
    let_it_be(:other_version) { create(:composer_package_sti, project: project, name: composer_package.name) }

    let(:user) { maintainer }
    let(:boundary_object) { project }
    let(:fields) do
      <<~FIELDS
        id
        versions { nodes { id } }
        tags { nodes { name } }
        _links { webPath }
        userPermissions { destroyPackage }
        metadata { ... on ComposerMetadata { targetSha composerJson { name } } }
        packageFiles { nodes { id } }
      FIELDS
    end

    let(:query) { graphql_query_for(:package, { id: package_global_id }, fields) }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_package

    it 'returns the package and its other versions to a token that can read packages', :aggregate_failures do
      pat = create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project), permissions: %w[read_package])

      post_graphql(query, token: { personal_access_token: pat })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:package, :id)).to eq(composer_package.to_global_id.to_s)
      expect(graphql_data_at(:package, :versions, :nodes).pluck('id'))
        .to contain_exactly(other_version.to_global_id.to_s)
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
      let(:skipped_data_path) { %i[package tags nodes name] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
      let(:skipped_data_path) { %i[package _links webPath] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
      let(:skipped_data_path) { %i[package userPermissions destroyPackage] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
      let(:skipped_data_path) { %i[package metadata targetSha] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
      let(:skipped_data_path) { %i[package metadata composerJson name] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
      let(:skipped_data_path) { [:package, :packageFiles, :nodes, 0, :id] }
    end

    context 'when the package is in another project the user can read' do
      let_it_be(:other_project) { create(:project, group: group, maintainers: maintainer) }
      let_it_be(:other_package) { create(:generic_package, project: other_project) }

      let(:package_global_id) { global_id_of(other_package) }
      let(:fields) { 'id' }

      it 'does not return the package to a token for the first project only', :aggregate_failures do
        pat = create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project), permissions: %w[read_package])

        post_graphql(query, token: { personal_access_token: pat })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:package)).to be_nil
      end

      it 'returns the package to a token that also covers its project', :aggregate_failures do
        pat = create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project), permissions: %w[read_package],
          additional_scopes: [{ boundary: ::Authz::Boundary.for(other_project), permissions: %w[read_package] }])

        post_graphql(query, token: { personal_access_token: pat })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:package, :id)).to eq(other_package.to_global_id.to_s)
      end
    end

    context 'with a Conan package' do
      let_it_be(:conan_package) { create(:conan_package, project: project) }

      let(:package_global_id) { global_id_of(conan_package) }
      let(:fields) do
        <<~FIELDS
          metadata { ... on ConanMetadata { id } }
          packageFiles { nodes { fileMetadata { ... on ConanFileMetadata { id } } } }
        FIELDS
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { %i[package metadata id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { [:package, :packageFiles, :nodes, 0, :fileMetadata, :id] }
      end
    end

    context 'with a Helm package' do
      let_it_be(:helm_package) do
        create(:helm_package, project: project).tap do |package|
          file_metadatum = package.package_files.first.helm_file_metadatum
          file_metadatum.update!(metadata: file_metadatum.metadata.merge(
            'dependencies' => [{ 'name' => 'redis' }], 'maintainers' => [{ 'name' => 'Jane' }]
          ))
        end
      end

      let(:package_global_id) { global_id_of(helm_package) }
      let(:fields) do
        <<~FIELDS
          packageFiles {
            nodes {
              fileMetadata {
                ... on HelmFileMetadata { channel metadata { name dependencies { name } maintainers { name } } }
              }
            }
          }
        FIELDS
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { [:package, :packageFiles, :nodes, 0, :fileMetadata, :channel] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { [:package, :packageFiles, :nodes, 0, :fileMetadata, :metadata, :name] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) do
          [:package, :packageFiles, :nodes, 0, :fileMetadata, :metadata, :dependencies, 0, :name]
        end
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) do
          [:package, :packageFiles, :nodes, 0, :fileMetadata, :metadata, :maintainers, 0, :name]
        end
      end
    end

    context 'with a Maven package' do
      let_it_be(:maven_package) { create(:maven_package, project: project) }

      let(:package_global_id) { global_id_of(maven_package) }
      let(:fields) { 'metadata { ... on MavenMetadata { id } }' }

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { %i[package metadata id] }
      end
    end

    context 'with a NuGet package' do
      let_it_be(:nuget_package) { create(:nuget_package, :with_metadatum, project: project) }
      let_it_be(:dependency_link) do
        create(:packages_dependency_link, :with_nuget_metadatum, package: nuget_package,
          dependency: create(:packages_dependency, project: project))
      end

      let(:package_global_id) { global_id_of(nuget_package) }
      let(:fields) do
        <<~FIELDS
          metadata { ... on NugetMetadata { id } }
          dependencyLinks {
            nodes { id dependency { id } metadata { ... on NugetDependencyLinkMetadata { id } } }
          }
        FIELDS
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { %i[package metadata id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { [:package, :dependencyLinks, :nodes, 0, :id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { [:package, :dependencyLinks, :nodes, 0, :dependency, :id] }
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { [:package, :dependencyLinks, :nodes, 0, :metadata, :id] }
      end
    end

    context 'with a PyPI package' do
      let_it_be(:pypi_package) { create(:pypi_package, project: project) }

      let(:package_global_id) { global_id_of(pypi_package) }
      let(:fields) { 'metadata { ... on PypiMetadata { id } }' }

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package do
        let(:skipped_data_path) { %i[package metadata id] }
      end
    end

    context 'with a Terraform module' do
      let_it_be(:terraform_module) { create(:terraform_module_package, project: project) }
      let_it_be(:terraform_module_metadatum) do
        module_fields = {
          inputs: [{ name: 'region', type: 'string' }],
          outputs: [{ name: 'vpc_id' }],
          dependencies: { modules: [{ name: 'network' }], providers: [{ name: 'aws' }] }
        }

        create(:terraform_module_metadatum, package: terraform_module, fields: {
          root: { readme: 'README', **module_fields },
          submodules: { 'submodule1' => { readme: 'submodule1 README', **module_fields } },
          examples: { 'example1' => module_fields.except(:dependencies) }
        })
      end

      let(:package_global_id) { global_id_of(terraform_module) }
      let(:module_fields) do
        'inputs { name } outputs { name } dependencies { modules { name } providers { name } }'
      end

      let(:fields) do
        <<~FIELDS
          metadata {
            ... on TerraformModuleMetadata {
              id
              fields {
                root { readme #{module_fields} }
                submodules { name #{module_fields} }
                examples { name inputs { name } outputs { name } }
              }
            }
          }
        FIELDS
      end

      where(:skipped_data_path) do
        [
          [%i[package metadata id]],
          [[:package, :metadata, :fields, :submodules, 0, :name]],
          [%i[package metadata fields root readme]],
          [[:package, :metadata, :fields, :examples, 0, :name]],
          [[:package, :metadata, :fields, :root, :dependencies, :modules, 0, :name]],
          [[:package, :metadata, :fields, :root, :dependencies, :providers, 0, :name]],
          [[:package, :metadata, :fields, :submodules, 0, :dependencies, :modules, 0, :name]],
          [[:package, :metadata, :fields, :root, :inputs, 0, :name]],
          [[:package, :metadata, :fields, :submodules, 0, :inputs, 0, :name]],
          [[:package, :metadata, :fields, :examples, 0, :inputs, 0, :name]],
          [[:package, :metadata, :fields, :root, :outputs, 0, :name]],
          [[:package, :metadata, :fields, :submodules, 0, :outputs, 0, :name]],
          [[:package, :metadata, :fields, :examples, 0, :outputs, 0, :name]]
        ]
      end

      with_them do
        it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_package
      end
    end
  end
end
