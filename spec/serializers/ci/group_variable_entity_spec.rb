# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::GroupVariableEntity, feature_category: :pipeline_composition do
  let(:variable) { build(:ci_group_variable) }
  let(:entity) { described_class.new(variable) }

  describe '#as_json' do
    subject(:json) { entity.as_json }

    it 'contains required fields' do
      expect(json.keys).to contain_exactly(
        :id, :key, :description, :value, :protected, :variable_type, :environment_scope, :raw, :masked, :hidden
      )
    end
  end
end
