# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::FakePolicyPlatformClient, feature_category: :security_policy_management do
  let(:platform) { Govern::PolicyPlatform }
  let(:organization) { build_stubbed(:organization, uuid: '0193a0c2-7b1e-7cc0-8a4f-3b5c2d1e0f9a') }
  let(:user) { build_stubbed(:user) }
  let(:attributes) { { display_name: 'Nightly freeze', trigger_key: 'deployment_requested', mode: 'enforce' } }

  let(:seeder) { described_class.new(organization: organization, user: build_stubbed(:user)) }

  let(:without_user) { described_class.new(organization: organization) }
  let!(:policy) { seeder.create_policy(attributes) }

  subject(:client) { described_class.new(organization: organization, user: user) }

  describe '#update_policy' do
    it 'applies the masked fields and bumps the version and etag', :aggregate_failures do
      updated = client.update_policy(policy.name, { display_name: 'Renamed' }, etag: policy.etag)

      expect(updated.display_name).to eq('Renamed')
      expect(updated.mode).to eq(policy.mode)
      expect(updated.version).to eq(policy.version + 1)
      expect(updated.etag).not_to eq(policy.etag)
      expect(client.find_policy(policy.name)).to eq(updated)
    end

    it 'raises Conflict for a stale etag and leaves the policy alone', :aggregate_failures do
      expect { client.update_policy(policy.name, { display_name: 'Renamed' }, etag: 'stale') }
        .to raise_error(platform::Conflict)
      expect(client.find_policy(policy.name)).to eq(policy)
    end

    it 'skips the staleness check without an etag' do
      expect(client.update_policy(policy.name, { display_name: 'Renamed' }).display_name).to eq('Renamed')
    end

    it 'keeps the version when nothing changes' do
      expect(client.update_policy(policy.name, { display_name: policy.display_name }).version).to eq(policy.version)
    end

    it 'raises ValidationError without attributes' do
      expect { client.update_policy(policy.name, {}) }.to raise_error(platform::ValidationError, /update_mask/)
    end

    it 'raises ValidationError when the update sets the deleted state' do
      expect { client.update_policy(policy.name, { lifecycle_state: 'deleted' }) }
        .to raise_error(platform::ValidationError, /not settable/)
    end

    it 'raises AlreadyExists when the name is taken' do
      other = seeder.create_policy(attributes.merge(display_name: 'Other'))

      expect { client.update_policy(other.name, { display_name: 'Nightly freeze' }) }
        .to raise_error(platform::AlreadyExists)
    end

    it 'raises NotFound for an unknown policy' do
      expect { client.update_policy("#{organization_name}/policies/missing", { display_name: 'x' }) }
        .to raise_error(platform::NotFound)
    end

    context 'when moving the owner' do
      let(:attributes) { super().merge(trigger_key: 'project.after_create', owner_namespace_id: 5) }

      it 'moves to an ancestor that the traversal ids prove' do
        updated = client.update_policy(policy.name, { owner_namespace_id: 1 }, current_owner_traversal_ids: [1, 5])

        expect(updated.owner_namespace_id).to eq(1)
      end

      it 'moves to the organization' do
        updated = client.update_policy(policy.name, { owner_namespace_id: nil })

        expect(updated.owner_namespace_id).to be_nil
      end

      it 'refuses a move that the traversal ids do not prove' do
        expect { client.update_policy(policy.name, { owner_namespace_id: 1 }) }
          .to raise_error(platform::ValidationError, /ancestor/)
      end

      it 'refuses traversal ids that do not end at the current owner' do
        expect { client.update_policy(policy.name, { owner_namespace_id: 1 }, current_owner_traversal_ids: [1, 6]) }
          .to raise_error(platform::ValidationError, /ancestor/)
      end
    end

    it 'refuses the write without a user' do
      expect { without_user.update_policy(policy.name, { display_name: 'x' }) }
        .to raise_error(ArgumentError, /needs a user/)
    end
  end

  describe 'a client pinned for one caller' do
    let(:pinned) { described_class::Pinned.new(seeder, user) }

    it 'forwards writes for a user', :aggregate_failures do
      updated = pinned.update_policy(policy.name, { display_name: 'Renamed' })

      expect(updated.display_name).to eq('Renamed')
      expect(pinned.delete_policy(policy.name)).to be(true)
    end

    context 'without a user' do
      let(:user) { nil }

      it 'refuses every write', :aggregate_failures do
        expect { pinned.create_policy(attributes) }.to raise_error(ArgumentError, /needs a user/)
        expect { pinned.update_policy(policy.name, { display_name: 'x' }) }
          .to raise_error(ArgumentError, /needs a user/)
        expect { pinned.delete_policy(policy.name) }.to raise_error(ArgumentError, /needs a user/)
      end
    end
  end

  describe '#delete_policy' do
    it 'soft deletes the policy so it can no longer be found', :aggregate_failures do
      expect(client.delete_policy(policy.name, etag: policy.etag)).to be(true)
      expect { client.find_policy(policy.name) }.to raise_error(platform::NotFound)
      expect(client.list_policies.items).to be_empty
    end

    it 'raises Conflict for a stale etag and keeps the policy', :aggregate_failures do
      expect { client.delete_policy(policy.name, etag: 'stale') }.to raise_error(platform::Conflict)
      expect(client.find_policy(policy.name)).to eq(policy)
    end

    it 'raises NotFound when deleted twice' do
      client.delete_policy(policy.name)

      expect { client.delete_policy(policy.name) }.to raise_error(platform::NotFound)
    end

    it 'refuses the write without a user' do
      expect { without_user.delete_policy(policy.name) }.to raise_error(ArgumentError, /needs a user/)
    end
  end

  def organization_name
    "organizations/#{organization.uuid}"
  end
end
