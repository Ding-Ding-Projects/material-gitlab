# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::StarrersController, feature_category: :groups_and_projects do
  let(:user_1) { create(:user, :with_namespace, name: 'John') }
  let(:user_2) { create(:user, name: 'Michael') }
  let(:private_user) { create(:user, :with_namespace, name: 'Michael Douglas', private_profile: true) }
  let(:blocked_user) { create(:user, state: 'blocked') }
  let(:admin) { create(:admin, :with_namespace) }
  let(:project) { create(:project, :public) }

  before do
    create(:users_star_project, project: project, user: user_1)
    create(:users_star_project, project: project, user: user_2)
    create(:users_star_project, project: project, user: private_user)
    create(:users_star_project, project: project, user: blocked_user)
  end

  describe 'GET /:namespace/:project/-/starrers' do
    def get_starrers(search: nil)
      get project_starrers_path(project), params: { search: search }
    end

    def user_ids
      Capybara.string(response.body).all('.js-user-link').map { |link| link['data-user-id'].to_i }
    end

    shared_examples 'starrers counts' do
      it 'starrers counts are correct' do
        expect(Capybara.string(response.body)).to have_css('.nav-text', text: '3 starrers: 2 public and 1 private')
      end
    end

    it 'avoids N+1s loading users', :request_store do
      get_starrers

      control = ActiveRecord::QueryRecorder.new { get_starrers }

      create_list(:user, 5).each { |user| create(:users_star_project, project: project, user: user) }

      expect { get_starrers }.not_to exceed_query_limit(control)
    end

    context 'when project is public' do
      before do
        project.update_attribute(:visibility_level, Project::PUBLIC)
      end

      context 'when no user is logged in' do
        context 'with no searching' do
          before do
            get_starrers
          end

          it 'only users with public profiles are visible' do
            expect(user_ids).to contain_exactly(user_1.id, user_2.id)
          end

          it 'non-active users are not visible' do
            expect(user_ids).not_to include(blocked_user.id)
          end

          include_examples 'starrers counts'
        end

        context 'when searching by user' do
          before do
            get_starrers(search: 'Michael')
          end

          it 'only users with public profiles are visible' do
            expect(user_ids).to contain_exactly(user_2.id)
          end

          include_examples 'starrers counts'
        end
      end

      context 'when public user is logged in' do
        before do
          sign_in(user_1)
        end

        context 'with no searching' do
          before do
            get_starrers
          end

          it 'their star is also visible' do
            expect(user_ids).to contain_exactly(user_1.id, user_2.id)
          end

          include_examples 'starrers counts'
        end

        context 'when searching by user' do
          before do
            get_starrers(search: 'Michael')
          end

          it 'only users with public profiles are visible' do
            expect(user_ids).to contain_exactly(user_2.id)
          end

          include_examples 'starrers counts'
        end
      end

      context 'when private user is logged in' do
        before do
          sign_in(private_user)
        end

        context 'with no searching' do
          before do
            get_starrers
          end

          it 'their star is also visible' do
            expect(user_ids).to contain_exactly(user_1.id, user_2.id, private_user.id)
          end

          include_examples 'starrers counts'
        end

        context 'when searching by user' do
          before do
            get_starrers(search: 'Michael')
          end

          it 'only users with public profiles are visible' do
            expect(user_ids).to contain_exactly(user_2.id, private_user.id)
          end

          include_examples 'starrers counts'
        end
      end

      context 'when admin is logged in' do
        before do
          sign_in(admin)
        end

        context 'with no searching' do
          before do
            get_starrers
          end

          it 'all users are visible' do
            expect(user_ids).to include(user_1.id, user_2.id, private_user.id)
          end

          include_examples 'starrers counts'
        end

        context 'when searching by user' do
          before do
            get_starrers(search: 'Michael')
          end

          it 'public and private starrers are visible' do
            expect(user_ids).to contain_exactly(user_2.id, private_user.id)
          end

          include_examples 'starrers counts'
        end
      end
    end

    context 'when project is private' do
      before do
        project.update!(visibility_level: Project::PRIVATE)
      end

      it 'starrers are not visible for non logged in users' do
        get_starrers

        expect(response).to redirect_to(new_user_session_path)
      end

      context 'when user is logged in' do
        before do
          sign_in(project.creator)
          get_starrers
        end

        it 'only users with public profiles are visible' do
          expect(user_ids).to contain_exactly(user_1.id, user_2.id)
        end

        include_examples 'starrers counts'
      end
    end
  end
end
