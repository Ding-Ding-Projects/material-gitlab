# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AnalyticsBuildSerializer, feature_category: :continuous_integration do
  let(:resource) { build_stubbed(:ci_build) }

  subject(:json) { described_class.new.represent(resource) }

  context 'when there is a single object provided' do
    it 'contains important elements of analyticsBuild' do
      expect(json)
        .to include(:name, :branch, :short_sha, :date, :total_time, :url, :author)
    end
  end
end
