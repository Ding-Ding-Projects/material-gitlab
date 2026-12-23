# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mutations::Todos::Create, feature_category: :notifications do
  include GraphqlHelpers

  context 'with epics as target' do
    before do
      stub_licensed_features(epics: true)
    end

    it_behaves_like 'create todo mutation' do
      let_it_be(:group) { create(:group, :private) }
      let_it_be(:target) { create(:epic, group: group) }
    end
  end

  context 'with a note on a group-level epic work item' do
    let_it_be(:current_user) { create(:user) }
    let_it_be(:group) { create(:group, :public) }
    let_it_be(:epic) { create(:work_item, :epic, :group_level, namespace: group) }
    let_it_be(:note) { create(:note, project: nil, namespace: group, noteable: epic) }

    let(:mutation) { described_class.new(object: nil, context: query_context, field: nil) }

    subject(:resolve) { mutation.resolve(target_id: global_id_of(epic), note_id: global_id_of(note)) }

    before do
      stub_licensed_features(epics: true)
    end

    it 'tracks the create_todo_for_comment event with the group as the namespace' do
      expect { resolve }
        .to trigger_internal_events('create_todo_for_comment')
        .with(user: current_user, project: nil, namespace: group,
          category: 'Mutations::Todos::Create', additional_properties: { label: 'epic' })
    end
  end
end
