# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::ForksController, feature_category: :source_code_management do
  describe 'GET #index' do
    let_it_be(:project) { create(:project, :public, :small_repo) }
    let_it_be(:fork_network) { create(:fork_network, root_project: project) }

    before_all do
      create_list(:project, 2, :public).each do |fork|
        create(:fork_network_member, fork_network: fork_network, project: fork, forked_from_project: project)
      end
    end

    before do
      allow(Kaminari.config).to receive(:default_per_page).and_return(1)
    end

    it 'paginates without counting the forks for the pager', :aggregate_failures do
      recorder = ActiveRecord::QueryRecorder.new { get project_forks_path(project) }

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to have_css('a[data-testid="kaminari-pagination-next"]')
      expect(recorder.log.grep(/SELECT COUNT\(\*\) FROM "projects" WHERE .*"fork_network_members"/)).to be_empty
    end
  end
end
