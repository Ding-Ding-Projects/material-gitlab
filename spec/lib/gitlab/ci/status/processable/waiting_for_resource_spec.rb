# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Status::Processable::WaitingForResource, feature_category: :continuous_integration do
  let(:user) { create(:user) }
  let(:processable) { create(:ci_build, :waiting_for_resource, :resource_group) }

  subject(:status) { described_class.new(Gitlab::Ci::Status::Core.new(processable, user)) }

  it 'fabricates status with correct details' do
    expect(status.has_action?).to be false
  end

  context 'when resource is retained by a build' do
    before do
      processable.resource_group.assign_resource_to(create(:ci_build))
    end

    it 'fabricates status with correct details' do
      expect(status.has_action?).to be true
      expect(status.action_path).to include 'jobs'
    end
  end

  describe '#illustration' do
    it { expect(status.illustration).to include(:image, :size, :title) }

    it 'includes the resource group key in the title' do
      expected_title = format(
        _('This job is waiting for resource: %{resource_group}'),
        resource_group: processable.resource_group.key
      )

      expect(status.illustration[:title]).to eq(expected_title)
    end
  end

  describe '.matches?' do
    subject(:matches) { described_class.matches?(processable, user) }

    context 'when processable is waiting for resource' do
      let(:processable) { create(:ci_build, :waiting_for_resource) }

      it 'is a correct match' do
        expect(matches).to be true
      end
    end

    context 'when processable is not waiting for resource' do
      let(:processable) { create(:ci_build) }

      it 'does not match' do
        expect(matches).to be false
      end
    end
  end
end
