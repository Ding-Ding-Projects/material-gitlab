# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::CreateLinkedIssueService, '#execute', feature_category: :vulnerability_management do
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be_with_reload(:vulnerability) { create(:vulnerability, :with_findings, project: project) }

  subject(:result) do
    described_class.new(vulnerability, current_user: user).execute
  end

  before do
    stub_licensed_features(security_dashboard: true)
  end

  it 'creates an issue and links it to the vulnerability', :aggregate_failures do
    expect { result }.to change { Issue.count }.by(1).and change { Vulnerabilities::IssueLink.count }.by(1)

    expect(result).to be_success
    issue_link = vulnerability.issue_links.last
    expect(issue_link).to be_created
    expect(issue_link.issue).to eq(result.payload[:issue])
  end

  context 'when the issue cannot be created' do
    before do
      allow_next_instance_of(Issues::CreateFromVulnerabilityService) do |service|
        allow(service).to receive(:execute).and_return({ status: :error, message: 'Unable to create issue' })
      end
    end

    it 'returns an error without creating a link', :aggregate_failures do
      expect { result }.not_to change { Vulnerabilities::IssueLink.count }

      expect(result).to be_error
      expect(result.reason).to eq(:issue)
      expect(result.message).to eq('Unable to create issue')
    end
  end

  context 'when the vulnerability already has a created issue link' do
    before do
      create(:vulnerabilities_issue_link, :created, vulnerability: vulnerability)
    end

    it 'deletes the new issue and returns an error', :aggregate_failures do
      expect { result }.to not_change { Issue.count }.and not_change { Vulnerabilities::IssueLink.count }

      expect(result).to be_error
      expect(result.reason).to eq(:issue_link)
    end
  end

  context 'when the user cannot link issues to vulnerabilities' do
    let_it_be(:user) { create(:user, reporter_of: project) }

    it 'raises an access denied error without creating an issue' do
      expect(Issues::CreateFromVulnerabilityService).not_to receive(:new)

      expect { expect { result }.to raise_error(Gitlab::Access::AccessDeniedError) }.not_to change { Issue.count }
    end
  end
end
