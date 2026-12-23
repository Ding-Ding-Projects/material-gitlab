# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/projects/_project_card.html.haml', feature_category: :shared do
  let(:project) { build(:project) }

  before do
    allow(view).to receive_messages(
      current_application_settings: Gitlab::CurrentSettings.current_application_settings,
      can?: true
    )
  end

  it 'renders as a card component' do
    render 'shared/projects/project_card', use_creator_avatar: true, project: project

    expect(rendered).to have_css('.gl-card')
  end

  it 'renders creator avatar if project has a creator' do
    render 'shared/projects/project_card', use_creator_avatar: true, project: project

    expect(rendered).to have_css('img.gl-avatar')
  end

  it 'renders a generic avatar if project does not have a creator' do
    project.creator = nil

    render 'shared/projects/project_card', use_creator_avatar: true, project: project

    expect(rendered).to have_css('.gl-avatar-identicon')
  end

  context 'with project topics' do
    let(:project_with_topics) { build_stubbed(:project, topics: [build_stubbed(:topic, name: 'topic1')]) }

    it 'renders topics' do
      render 'shared/projects/project_card', use_creator_avatar: true, project: project_with_topics

      expect(rendered).to have_css('[data-testid="project_topic_list"]')
    end

    context 'when the user cannot read topics' do
      before do
        allow(view).to receive(:can?).with(anything, :read_topic).and_return(false)
      end

      it 'does not render topics' do
        render 'shared/projects/project_card', use_creator_avatar: true, project: project_with_topics

        expect(rendered).to have_no_css('[data-testid="project_topic_list"]')
      end
    end
  end

  describe 'description' do
    before do
      project.description = 'A project description'
    end

    it 'renders the project description' do
      render 'shared/projects/project_card', project: project, pipeline_status: false

      expect(rendered).to have_css('.description', text: 'A project description')
    end

    context 'when show_last_commit_as_description is true' do
      let(:commit) { build(:commit, project: project, safe_message: 'Fix the login page') }

      before do
        allow(project).to receive(:commit).and_return(commit)
      end

      it 'renders the last commit in place of the description', :aggregate_failures do
        render 'shared/projects/project_card',
          project: project, pipeline_status: false, show_last_commit_as_description: true

        expect(rendered).to have_link('Fix the login page', href: project_commit_path(project, commit))
        expect(rendered).to have_no_text('A project description')
      end

      context 'when the user cannot read commit statuses' do
        before do
          allow(view).to receive(:can?).with(anything, :read_commit_status, project).and_return(false)
        end

        it 'renders the description instead of the last commit', :aggregate_failures do
          render 'shared/projects/project_card',
            project: project, pipeline_status: false, show_last_commit_as_description: true

          expect(rendered).to have_css('.description', text: 'A project description')
          expect(rendered).to have_no_link('Fix the login page')
        end
      end
    end
  end
end
