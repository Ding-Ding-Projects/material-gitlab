# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ExportCsv::BaseService, feature_category: :importers do
  let_it_be(:issue) { create(:issue) }
  let_it_be(:relation) { Issue.all }
  let_it_be(:resource_parent) { issue.project }

  subject(:service) { described_class.new(relation, resource_parent) }

  describe '#email' do
    it 'raises NotImplementedError' do
      user = create(:user)

      expect { service.email(user) }.to raise_error(NotImplementedError)
    end
  end

  describe '#header_to_value_hash' do
    it 'raises NotImplementedError' do
      expect { service.send(:header_to_value_hash) }.to raise_error(NotImplementedError)
    end
  end

  describe '#associations_to_preload' do
    it 'return []' do
      expect(service.send(:associations_to_preload)).to eq([])
    end
  end
end
