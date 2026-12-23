# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BuildArtifactEntity do
  let(:job) { build_stubbed(:ci_build) }
  let(:artifact) do
    build_stubbed(:ci_job_artifact, :codequality, expire_at: 1.hour.from_now, job: job, project: job.project)
  end

  let(:options) { { request: double } }

  let(:entity) do
    described_class.represent(artifact, options)
  end

  describe '#as_json' do
    subject(:json) { entity.as_json }

    it 'contains job name' do
      expect(json[:name]).to eq "test:codequality"
    end

    it 'exposes information about the file type' do
      expect(json).to include(:file_type)
    end

    it 'exposes information about expiration of artifacts' do
      expect(json).to include(:expired, :expire_at)
    end

    it 'exposes the artifact download path' do
      expect(json[:path]).to include "jobs/#{job.id}/artifacts/download?file_type=codequality"
    end

    context 'when project is specified in options' do
      let(:options) { super().merge(project: job.project) }

      it 'doesnt get a project from the artifact' do
        expect(artifact).not_to receive(:project)

        json
      end
    end
  end
end
