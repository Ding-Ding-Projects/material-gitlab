# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe API::Helpers::Pagination do
  subject(:instance) { Class.new.include(described_class).new }

  let(:paginator) { instance_double(Gitlab::Pagination::OffsetPagination) }
  let(:relation) { instance_double(ActiveRecord::Relation) }
  let(:expected_result) { instance_double(ActiveRecord::Relation) }

  it 'delegates to OffsetPagination' do
    expect(Gitlab::Pagination::OffsetPagination).to receive(:new).with(instance).and_return(paginator)
    expect(paginator).to receive(:paginate).with(relation).and_return(expected_result)

    expect(instance.paginate(relation)).to eq(expected_result)
  end
end
