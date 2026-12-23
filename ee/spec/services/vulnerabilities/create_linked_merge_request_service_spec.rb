# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::CreateLinkedMergeRequestService, '#execute', feature_category: :vulnerability_management do
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be_with_reload(:vulnerability) { create(:vulnerability, :with_findings, project: project) }

  # The repository is shared across examples, so each example uses its own branch.
  let(:source_branch) { "remediate/test-#{SecureRandom.hex(4)}" }
  let(:merge_request) do
    project.repository.add_branch(user, source_branch, project.default_branch)
    create(:merge_request, source_project: project, source_branch: source_branch)
  end

  let(:mr_result) { { status: :success, merge_request: merge_request } }

  subject(:result) do
    described_class.new(vulnerability, current_user: user, target_branch: 'feature').execute
  end

  before do
    stub_licensed_features(security_dashboard: true)

    allow(MergeRequests::CreateFromVulnerabilityDataService).to receive(:new)
      .with(project, vulnerability, user, target_branch: 'feature')
      .and_return(instance_double(MergeRequests::CreateFromVulnerabilityDataService, execute: mr_result))
  end

  it 'links the merge request to the vulnerability', :aggregate_failures do
    expect { result }.to change { Vulnerabilities::MergeRequestLink.count }.by(1)

    expect(result).to be_success
    expect(result.payload[:merge_request]).to eq(merge_request)
    expect(vulnerability.merge_request_links.last.merge_request).to eq(merge_request)
  end

  context 'when the merge request cannot be created' do
    let(:mr_result) { { status: :error, message: 'No remediations available for merge request' } }

    it 'returns an error without creating a link', :aggregate_failures do
      expect { result }.not_to change { Vulnerabilities::MergeRequestLink.count }

      expect(result).to be_error
      expect(result.reason).to eq(:merge_request)
      expect(result.message).to eq('No remediations available for merge request')
    end
  end

  context 'when the merge request cannot be linked' do
    before do
      allow_next_instance_of(VulnerabilityMergeRequestLinks::CreateService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'Link failed'))
      end
    end

    it 'deletes the merge request and its branch, and returns an error', :aggregate_failures do
      merge_request

      expect { result }.to change { MergeRequest.count }.by(-1)

      expect(project.repository.branch_exists?(source_branch)).to be(false)
      expect(result).to be_error
      expect(result.reason).to eq(:merge_request_link)
      expect(result.message).to eq('Link failed')
    end
  end

  context 'when the vulnerability has reached the merge request link limit' do
    before do
      allow(Vulnerabilities::MergeRequestLink).to receive(:limit_exceeded_for_vulnerability?)
        .with(vulnerability).and_return(true)
    end

    it 'deletes the merge request and its branch, and returns an error', :aggregate_failures do
      merge_request

      expect { result }.to change { MergeRequest.count }.by(-1)

      expect(project.repository.branch_exists?(source_branch)).to be(false)
      expect(result).to be_error
      expect(result.reason).to eq(:merge_request_link)
      expect(result.message).to start_with('Cannot link more than')
    end
  end

  context 'when the user cannot link merge requests to vulnerabilities' do
    let_it_be(:user) { create(:user, reporter_of: project) }

    it 'raises an access denied error without creating a merge request' do
      expect(MergeRequests::CreateFromVulnerabilityDataService).not_to receive(:new)

      expect { result }.to raise_error(Gitlab::Access::AccessDeniedError)
    end
  end
end
