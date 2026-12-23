# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::MergeRequests::ConflictType, feature_category: :code_review_workflow do
  let(:fields) { %i[our_path their_path content sections] }

  specify { expect(described_class.graphql_name).to eq('MergeRequestConflict') }
  specify { expect(described_class).to have_graphql_fields(fields) }

  it 'skips granular token authorization because the parent authorizes', :aggregate_failures do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:skip_reason]).to eq('parent_authorizes')
    expect(directive.arguments[:parent_authorizes]).to eq(%w[read_merge_request])
  end
end
