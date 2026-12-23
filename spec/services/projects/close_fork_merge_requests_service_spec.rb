# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::CloseForkMergeRequestsService, feature_category: :source_code_management do
  include ProjectForksHelper

  let_it_be(:user) { create(:user) }
  let_it_be_with_reload(:project) { create(:project, :public) }
  let(:forked_project) { fork_project(project, user) }

  subject(:service) { described_class.new(project: project, current_user: user) }

  describe '#execute' do
    let!(:merge_request_from_fork) do
      create(:merge_request, :skip_diff_creation, source_project: forked_project, target_project: project)
    end

    let!(:merge_request_to_fork) do
      create(:merge_request, :skip_diff_creation, source_project: project, target_project: forked_project)
    end

    let!(:merge_request_in_project) do
      create(:merge_request, :skip_diff_creation, source_project: project, target_project: project)
    end

    it 'closes the open merge requests from and to forks', :aggregate_failures do
      service.execute

      expect(merge_request_from_fork.reload).to be_closed
      expect(merge_request_to_fork.reload).to be_closed
      expect(merge_request_in_project.reload).to be_opened
    end

    it 'keeps the fork relationship', :aggregate_failures do
      service.execute

      expect(forked_project.reload.forked_from_project).to eq(project)
      expect(project.reload.fork_network.root_project).to eq(project)
    end

    context 'when the project is archived' do
      before do
        project.update!(archived: true)
      end

      it 'still closes the merge requests from forks' do
        service.execute

        expect(merge_request_from_fork.reload).to be_closed
      end
    end

    context 'when the project is not in a fork network' do
      let_it_be(:other_project) { create(:project) }

      it 'does nothing' do
        expect(MergeRequests::CloseService).not_to receive(:new)

        described_class.new(project: other_project, current_user: user).execute
      end
    end
  end
end
