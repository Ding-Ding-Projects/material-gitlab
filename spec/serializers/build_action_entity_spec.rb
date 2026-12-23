# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BuildActionEntity, feature_category: :continuous_integration do
  let(:job) { build_stubbed(:ci_build, name: 'test_job') }
  let(:request) { double('request') }
  let(:user) { build_stubbed(:user) }

  let(:entity) do
    described_class.new(job, request: request)
  end

  before do
    allow(request).to receive(:current_user).and_return(user)
  end

  describe '#as_json' do
    subject(:json) { entity.as_json }

    it 'contains original job name' do
      expect(json[:name]).to eq 'test_job'
    end

    it 'contains path to the action play' do
      expect(json[:path]).to include "jobs/#{job.id}/play"
    end

    it 'contains whether it is playable' do
      expect(json[:playable]).to eq job.playable?
    end

    context 'when job is scheduled' do
      let(:job) { build_stubbed(:ci_build, :scheduled) }

      it 'returns scheduled' do
        expect(json[:scheduled]).to be_truthy
      end

      it 'returns scheduled_at' do
        expect(json[:scheduled_at]).to eq(job.scheduled_at)
      end

      it 'returns unschedule path' do
        expect(json[:unschedule_path]).to include "jobs/#{job.id}/unschedule"
      end
    end
  end
end
