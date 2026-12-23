# frozen_string_literal: true

require 'fast_spec_helper'
require_relative '../../../../app/models/clusters/concerns/application_data'

RSpec.describe Clusters::Concerns::ApplicationData, feature_category: :deployment_management do
  let(:application_class) do
    Class.new do
      include Clusters::Concerns::ApplicationData

      def name
        'ingress'
      end
    end
  end

  subject(:application) { application_class.new }

  describe '#values' do
    it 'reads the values file of the chart as a string path' do
      allow(File).to receive(:read).and_call_original
      expect(File).to receive(:read).with(Rails.root.join('vendor/ingress/values.yaml').to_s).and_return('values')

      expect(application.values).to eq('values')
    end
  end
end
