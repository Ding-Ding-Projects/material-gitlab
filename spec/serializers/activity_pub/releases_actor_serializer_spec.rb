# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ActivityPub::ReleasesActorSerializer, feature_category: :groups_and_projects do
  let(:project) { build_stubbed(:project, name: 'Fooify', path: 'fooify') }

  context 'when there is a single object provided' do
    subject(:json) { described_class.new.represent(project, outbox: '/outbox', inbox: '/inbox') }

    it 'serializes the actor attributes' do
      expect(json).to include(:id, :type, :preferredUsername, :name, :content, :context)
    end
  end
end
