# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Users::ProjectVisit, feature_category: :navigation do
  let_it_be(:entity) { create(:project) }
  let_it_be(:user) { create(:user) }
  let_it_be(:base_time) { DateTime.now }

  it_behaves_like 'namespace visits model'

  it_behaves_like 'cleanup by a loose foreign key' do
    let!(:model) { create(:project_visit, entity_id: entity.id, user_id: user.id, visited_at: base_time) }
    let!(:parent) { entity }
  end

  it_behaves_like 'cleanup by a loose foreign key' do
    let!(:model) { create(:project_visit, entity_id: entity.id, user_id: user.id, visited_at: base_time) }
    let!(:parent) { user }
  end

  describe '#frecent_projects' do
    let_it_be(:project1) { create(:project) }
    let_it_be(:project2) { create(:project) }

    before do
      # Two visits rank project1 first; equal scores have no defined order.
      [
        [project1.id, 1.day.ago],
        [project1.id, 1.day.ago],
        [project2.id, 2.days.ago]
      ].each do |id, datetime|
        described_class.create!(entity_id: id, user_id: user.id, visited_at: datetime)
      end
    end

    it "returns the associated frecently visited projects" do
      expect(described_class.frecent_projects(user_id: user.id)).to eq([
        project1,
        project2
      ])
    end

    it 'skips visited projects that no longer exist' do
      described_class.create!(entity_id: non_existing_record_id, user_id: user.id, visited_at: 1.hour.ago)

      expect(described_class.frecent_projects(user_id: user.id)).to eq([project1, project2])
    end

    context 'when the current Organization is isolated' do
      let_it_be_with_reload(:current_organization) { create(:organization) }
      let_it_be(:project_in_organization) do
        create(:project, group: create(:group, organization: current_organization))
      end

      include_context 'with an isolated current organization'

      before do
        other_projects = create_list(:project, described_class::MAX_FRECENT_ITEMS)

        other_projects.each do |project|
          2.times { described_class.create!(entity_id: project.id, user_id: user.id, visited_at: 1.hour.ago) }
        end

        described_class.create!(entity_id: project_in_organization.id, user_id: user.id, visited_at: 1.hour.ago)
      end

      it 'returns Organization projects ranked below projects in other Organizations' do
        expect(described_class.frecent_projects(user_id: user.id)).to eq([project_in_organization])
      end
    end
  end
end
