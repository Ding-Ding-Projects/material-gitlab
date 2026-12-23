# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::MobileApp::AppleAppSiteAssociation, feature_category: :mobile do
  let(:team_id) { 'ABCDE12345' }
  let(:topic) { 'com.example.app' }

  subject(:association) { described_class.new }

  before do
    stub_config(mobile_push: { apns: { team_id: team_id, topic: topic } })
  end

  describe '#available?' do
    it { is_expected.to be_available }

    context 'when no team ID is configured' do
      let(:team_id) { nil }

      it { is_expected.not_to be_available }
    end

    context 'when the team ID is blank' do
      let(:team_id) { '' }

      it { is_expected.not_to be_available }
    end

    context 'when the topic is blank' do
      let(:topic) { '' }

      it { is_expected.not_to be_available }
    end
  end

  describe '#to_h' do
    subject(:details) { association.to_h.dig(:applinks, :details) }

    it 'has one entry, for the app ID built from the team ID and the topic', :aggregate_failures do
      expect(details.size).to eq(1)
      expect(details.first[:appIDs]).to eq(['ABCDE12345.com.example.app'])
      expect(details.first[:components]).to eq(described_class::COMPONENTS)
    end

    it 'serializes to the JSON shape iOS expects' do
      expect(association.to_h.as_json).to eq(
        'applinks' => {
          'details' => [
            {
              'appIDs' => ['ABCDE12345.com.example.app'],
              'components' => described_class::COMPONENTS
            }
          ]
        }
      )
    end
  end

  describe 'COMPONENTS' do
    subject(:components) { described_class::COMPONENTS }

    let(:exclusions) { components.select { |component| component['exclude'] } }
    let(:inclusions) { components.reject { |component| component['exclude'] } }

    it 'is frozen' do
      expect(components).to be_frozen
      expect(components).to all(be_frozen)
    end

    # iOS uses the first component that matches a URL.
    it 'lists every exclusion before the first inclusion' do
      expect(components).to eq(exclusions + inclusions)
    end

    describe 'the links iOS hands to the app' do
      using RSpec::Parameterized::TableSyntax

      # @note iOS matches a pattern against the whole path: `*` is any run of
      #   characters and `?` is exactly one.
      def pattern_regex(pattern)
        /\A#{Regexp.escape(pattern).gsub('\*', '.*').gsub('\?', '.')}\z/
      end

      def claimed?(path)
        first_match = components.find { |component| pattern_regex(component['/']).match?(path) }

        first_match.present? && !first_match['exclude']
      end

      where(:path, :claimed) do
        '/group/project/-/merge_requests/1'                  | true
        '/group/subgroup/project/-/merge_requests/1/diffs'   | true
        '/group/project/-/issues/1'                          | true
        '/group/project/-/work_items/1'                      | true
        '/groups/group/-/work_items/1'                       | true
        '/groups/group/-/epics/1'                            | true
        '/group/project/-/commit/6f6d7e7ed97bb5f0054f2b1df7' | true
        '/group/project/-/pipelines/1'                       | true
        '/group/project/-/pipelines/1/test_report'           | true
        '/group/project/-/jobs/1'                            | true
        '/group/project/-/merge_requests/new'                | false
        '/group/project/-/merge_requests/1/edit'             | false
        '/group/project/-/merge_requests/1/conflicts'        | false
        '/group/project/-/merge_requests/1.diff'             | false
        '/group/project/-/merge_requests/1.patch'            | false
        '/group/project/-/issues/new'                        | false
        '/group/project/-/issues/service_desk'               | false
        '/group/project/-/issues/incident/1'                 | false
        '/group/project/-/issues/1/edit'                     | false
        '/group/project/-/issues/1/designs'                  | false
        '/group/project/-/issues/1/designs/image.png'        | false
        '/group/project/-/work_items/new'                    | false
        '/group/project/-/work_items/views/1'                | false
        '/group/project/-/work_items/1/edit'                 | false
        '/group/project/-/work_items/1/designs'              | false
        '/group/project/-/work_items/1/designs/image.png'    | false
        '/groups/group/-/epics/new'                          | false
        '/groups/group/-/epics/1/edit'                       | false
        '/group/project/-/commit/6f6d7e7ed97bb5f0054f.diff'  | false
        '/group/project/-/pipelines/new'                     | false
        '/group/project/-/pipelines/charts'                  | false
        '/group/project/-/pipelines/latest'                  | false
        '/group/project/-/pipelines/main/latest'             | false
        '/group/project/-/pipelines/feature/branch/latest'   | false
        '/group/project/-/pipelines/2024/latest'             | false
        '/group/project/-/pipelines/settings'                | false
        '/group/project/-/jobs/artifacts/main/download'      | false
        '/group/project/-/jobs/1/artifacts/browse'           | false
        '/group/project/-/jobs/1/raw'                        | false
        '/group/project/-/jobs/1/terminal'                   | false
        '/api/v4/projects/1/-/work_items/1'                  | false
        '/group/project'                                     | false
        '/group/project/-/merge_requests'                    | false
        '/group/project/-/issues'                            | false
        '/group/project/-/blob/main/README.md'               | false
      end

      with_them do
        specify { expect(claimed?(path)).to be(claimed) }
      end
    end
  end
end
