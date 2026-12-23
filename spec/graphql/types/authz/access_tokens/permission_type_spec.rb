# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Authz::AccessTokens::PermissionType, feature_category: :permissions do
  using RSpec::Parameterized::TableSyntax
  include GraphqlHelpers

  let(:fields) do
    %w[name description action resource resource_name resource_description category category_name boundaries
      deprecated replaced_by]
  end

  specify { expect(described_class.graphql_name).to eq('AccessTokenPermission') }

  specify { expect(described_class).to have_graphql_fields(fields) }

  describe '#deprecated and #replaced_by' do
    include_context 'with a deprecated assignable permission'

    where(:name, :deprecated, :replaced_by) do
      'read_job'         | false | []
      'view_job'         | true  | %w[read_job]
      'read_retired_job' | true  | []
    end

    with_them do
      it 'says whether it is deprecated and returns the permissions that replace it', :aggregate_failures do
        definition = Authz::PermissionGroups::Assignable.get(name)

        expect(resolve_field(:deprecated, definition, current_user: nil)).to eq(deprecated)
        expect(resolve_field(:replaced_by, definition, current_user: nil)).to eq(replaced_by)
      end
    end
  end
end
