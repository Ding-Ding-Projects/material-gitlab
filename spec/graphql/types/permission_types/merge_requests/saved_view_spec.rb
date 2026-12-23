# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::PermissionTypes::MergeRequests::SavedView, feature_category: :code_review_workflow do
  specify { expect(described_class.graphql_name).to eq('MergeRequestSavedViewPermissions') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:update_saved_view, :delete_saved_view)
  end

  it 'skips granular token authorization because the parent authorizes', :aggregate_failures do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:skip_reason]).to eq('parent_authorizes')
    expect(directive.arguments[:parent_authorizes]).to eq(%w[read_saved_view])
  end
end
