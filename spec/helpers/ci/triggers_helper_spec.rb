# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::TriggersHelper do
  let(:project_id) { 1 }

  describe '.builds_trigger_url' do
    subject(:trigger_url) { helper.builds_trigger_url(project_id, ref: ref) }

    context 'with no ref' do
      let(:ref) { nil }

      specify { expect(trigger_url).to eq "#{Settings.gitlab.url}/api/v4/projects/1/trigger/pipeline" }
    end

    context 'with ref' do
      let(:ref) { 'master' }

      specify { expect(trigger_url).to eq "#{Settings.gitlab.url}/api/v4/projects/1/ref/master/trigger/pipeline" }
    end
  end

  describe '.integration_trigger_url' do
    subject(:integration_url) { helper.integration_trigger_url(integration) }

    let(:integration) { double(project_id: 1, to_param: 'param') }

    specify { expect(integration_url).to eq "#{Settings.gitlab.url}/api/v4/projects/1/integrations/param/trigger" }
  end
end
