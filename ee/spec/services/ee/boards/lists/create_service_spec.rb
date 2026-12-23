# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Boards::Lists::CreateService, feature_category: :planning_views do
  describe '#execute' do
    let_it_be(:group) { create(:group) }
    let_it_be_with_refind(:project) { create(:project, group: group) }
    let_it_be_with_refind(:board) { create(:board, project: project) }
    let_it_be(:user) { create(:user) }

    shared_examples 'creates a status list' do
      it 'creates status list' do
        response = service.execute(board)

        expect(response.success?).to be(true)
        expect(response.payload[:list].list_type).to eq('status')
      end
    end

    shared_examples 'returns error when status not found' do
      it 'returns an error' do
        response = service.execute(board)

        expect(response.success?).to be(false)
        expect(response.errors).to include('Status not found')
      end
    end

    shared_examples 'returns error when status list license unavailable' do
      it 'returns an error' do
        stub_licensed_features(board_status_lists: false)

        response = service.execute(board)

        expect(response.success?).to be(false)
        expect(response.errors).to include('Status lists not available with your current license')
      end
    end

    context 'when assignee_id param is sent' do
      let_it_be(:other_user) { create(:user) }

      before_all do
        project.add_developer(user)
        project.add_developer(other_user)
      end

      subject(:service) { described_class.new(project, user, 'assignee_id' => other_user.id) }

      before do
        stub_licensed_features(board_assignee_lists: true)
      end

      it 'creates a new assignee list' do
        response = service.execute(board)

        expect(response.success?).to be(true)
        expect(response.payload[:list].list_type).to eq('assignee')
      end

      it 'allows invited group members as assignee list' do
        invited_group = create(:group)
        invited_group_user = create(:user, guest_of: invited_group)

        create(:project_group_link, group: invited_group, project: project)

        service = described_class.new(project, user, 'assignee_id' => invited_group_user.id)
        response = service.execute(board)

        expect(response.success?).to be(true)
        expect(response.payload[:list].list_type).to eq('assignee')
        expect(response.payload[:list].user_id).to eq(invited_group_user.id)
      end
    end

    context 'when milestone_id param is sent' do
      let_it_be(:milestone) { create(:milestone, project: project) }

      before_all do
        project.add_developer(user)
      end

      subject(:service) { described_class.new(project, user, 'milestone_id' => milestone.id) }

      before do
        stub_licensed_features(board_milestone_lists: true)
      end

      it 'creates a milestone list when param is valid' do
        response = service.execute(board)

        expect(response.success?).to be(true)
        expect(response.payload[:list].list_type).to eq('milestone')
      end
    end

    context 'when iteration_id param is sent' do
      let_it_be(:iteration) { create(:iteration, iterations_cadence: create(:iterations_cadence, group: group)) }

      before_all do
        group.add_developer(user)
      end

      subject(:service) { described_class.new(project, user, 'iteration_id' => iteration.id) }

      before do
        stub_licensed_features(board_iteration_lists: true)
      end

      it 'creates an iteration list when param is valid' do
        response = service.execute(board)

        expect(response.success?).to be(true)
        expect(response.payload[:list].list_type).to eq('iteration')
      end

      context 'when iteration is from another group' do
        let_it_be(:iteration) { create(:iteration) }

        it 'returns an error' do
          response = service.execute(board)

          expect(response.success?).to be(false)
          expect(response.errors).to include('Iteration not found')
        end
      end

      it 'returns an error when license is unavailable' do
        stub_licensed_features(board_iteration_lists: false)

        response = service.execute(board)

        expect(response.success?).to be(false)
        expect(response.errors).to include('Iteration lists not available with your current license')
      end
    end

    context 'when status_id param is sent' do
      before_all do
        group.add_developer(user)
      end

      before do
        stub_licensed_features(board_status_lists: true, work_item_status: true)
      end

      context 'when namespace uses system-defined statuses' do
        subject(:service) { described_class.new(project, user, 'status_id' => 1) }

        it_behaves_like 'creates a status list'
        it_behaves_like 'returns error when status list license unavailable'

        context 'when status is not found' do
          subject(:service) { described_class.new(project, user, 'status_id' => 999) }

          it_behaves_like 'returns error when status not found'
        end
      end

      context 'when namespace uses custom statuses' do
        let(:custom_status) { create(:work_item_custom_status, namespace: group) }

        subject(:service) { described_class.new(project, user, 'status_id' => custom_status.id) }

        it_behaves_like 'creates a status list'
        it_behaves_like 'returns error when status list license unavailable'

        context 'when status is not found' do
          subject(:service) { described_class.new(project, user, 'status_id' => 0) }

          it_behaves_like 'returns error when status not found'
        end
      end
    end
  end
end
