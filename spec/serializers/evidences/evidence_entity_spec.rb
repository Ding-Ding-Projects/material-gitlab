# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Evidences::EvidenceEntity, feature_category: :release_evidence do
  let(:project) { build_stubbed(:project) }
  let(:release) { build_stubbed(:release, project: project) }
  let(:evidence) { build(:evidence, release: release) }
  let(:schema_file) { 'evidences/evidence' }

  subject(:json) { described_class.new(evidence).as_json }

  it 'exposes the expected fields' do
    expect(json.keys).to contain_exactly(:release)
  end

  context 'when a release is associated to a milestone' do
    let(:milestone) { build_stubbed(:milestone, project: project) }
    let(:release) { build_stubbed(:release, project: project, milestones: [milestone]) }

    context 'when a milestone has no issue associated with it' do
      it 'creates a valid JSON object' do
        expect(json[:release][:milestones].first[:issues]).to be_empty
        expect(json.to_json).to match_schema(schema_file)
      end
    end

    context 'when a milestone has no description' do
      let(:milestone) { build_stubbed(:milestone, project: project, description: nil) }

      it 'creates a valid JSON object' do
        expect(json[:release][:milestones].first[:description]).to be_nil
        expect(json.to_json).to match_schema(schema_file)
      end
    end

    context 'when a milestone has no due_date' do
      let(:milestone) { build_stubbed(:milestone, project: project, due_date: nil) }

      it 'creates a valid JSON object' do
        expect(json[:release][:milestones].first[:due_date]).to be_nil
        expect(json.to_json).to match_schema(schema_file)
      end
    end

    context 'when a milestone has an issue' do
      context 'when the issue has no description' do
        let(:issue) { build_stubbed(:issue, project: project, description: nil, state: 'closed') }
        let(:milestone) { build_stubbed(:milestone, project: project, issues: [issue]) }

        it 'creates a valid JSON object' do
          expect(json[:release][:milestones].first[:issues].first[:title]).to be_present
          expect(json.to_json).to match_schema(schema_file)
        end
      end
    end
  end

  context 'when a release is not associated to any milestone' do
    it 'creates a valid JSON object' do
      expect(json[:release][:milestones]).to be_empty
      expect(json.to_json).to match_schema(schema_file)
    end
  end
end
