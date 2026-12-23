# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Namespaces::MilestonesResolver, feature_category: :team_planning do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:parent_group) { create(:group, developers: user) }
  let_it_be(:group) { create(:group, parent: parent_group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: subgroup) }

  it 'includes ancestor groups, descendant groups, and descendant projects for a group namespace' do
    expect(MilestonesFinder).to receive(:new).with(hash_including(
      group_ids: contain_exactly(parent_group, group, subgroup),
      project_ids: contain_exactly(project)
    )).and_call_original

    resolve_milestones(group, include_ancestors: true, include_descendants: true)
  end

  it 'queries by project ID, includes ancestor groups, and ignores descendants for a project namespace' do
    expect(MilestonesFinder).to receive(:new).with(hash_including(
      group_ids: contain_exactly(parent_group, group, subgroup),
      project_ids: project.id,
      search_title: 'Sprint',
      state: 'closed',
      sort: :expired_last_due_date_desc
    )).and_call_original

    result = resolve_milestones(project.project_namespace, include_ancestors: true, include_descendants: true,
      search_title: 'Sprint', state: 'closed', sort: :expired_last_due_date_desc)

    expect(result).to be_a(::Gitlab::Graphql::Pagination::OffsetActiveRecordRelationConnection)
  end

  it 'is not ready for a user namespace' do
    user_with_namespace = create(:user, :with_namespace)
    resolver = resolver_instance(described_class, obj: user_with_namespace.namespace,
      ctx: query_context(user: user_with_namespace))

    expect(resolver.ready?).to be false
  end

  def resolve_milestones(namespace, **args)
    resolve(described_class, obj: namespace, args: args, ctx: { current_user: user }, arg_style: :internal)
  end
end
