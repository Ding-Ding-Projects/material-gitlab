# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::RotationState, feature_category: :cell do
  subject(:state) { build_state('rotation') }

  def build_state(rotation_id)
    described_class.new(rotation_id)
  end

  def audited(name)
    ::AuditEvents::InstanceAuditEvent.select { |event| event.details[:event_name] == name }
  end

  before do
    stub_licensed_features(admin_audit_log: true)
  end

  shared_examples 'an instance audit event' do |name, message|
    it 'is recorded on the instance, by the system, for the rotation', :aggregate_failures do
      event = audited(name).sole

      expect(event).to have_attributes(
        author_id: ::Gitlab::Audit::NullAuthor::UNAUTHENTICATED_AUTHOR_ID,
        author_name: '(System)',
        target_id: Cells::EncryptionKeyRotation.sole.id,
        target_type: 'Cells::EncryptionKeyRotation',
        target_details: 'db_key_base rotation rotation'
      )
      expect(event.details).to include(custom_message: message, key_family: 'db_key_base', rotation_id: 'rotation')
    end
  end

  describe 'when the rotation is first seen' do
    before do
      state.record_first_seen!
      state.record_first_seen!
      build_state('rotation').record_first_seen!
    end

    it_behaves_like 'an instance audit event', 'encryption_key_rotation_started', 'Encryption key rotation started'

    it 'is recorded once per rotation' do
      build_state('other rotation').record_first_seen!

      expect(audited('encryption_key_rotation_started').map { |event| event.details[:rotation_id] })
        .to contain_exactly('rotation', 'other rotation')
    end
  end

  it 'records the start when another write first sees the rotation' do
    state.pass_finished!('web_hooks', 0)

    expect(audited('encryption_key_rotation_started').size).to eq(1)
  end

  it 'does not record the start of a rotation another node created' do
    create(:encryption_key_rotation, rotation_id: 'rotation')
    allow(Cells::EncryptionKeyRotation).to receive(:find_rotation).and_return(nil)

    state.record_first_seen!

    expect(audited('encryption_key_rotation_started')).to be_empty
  end

  describe 'when a table is exhausted' do
    before do
      state.finish_table!('web_hooks', :exhausted)
      build_state('rotation').finish_table!('web_hooks', :exhausted)
    end

    it_behaves_like 'an instance audit event', 'encryption_key_rotation_table_exhausted',
      'Encryption key rotation could not verify table web_hooks; rows may remain on an older key'

    it 'names the table' do
      expect(audited('encryption_key_rotation_table_exhausted').sole.details).to include(table_name: 'web_hooks')
    end
  end

  it 'does not record a table that is done' do
    state.finish_table!('web_hooks', :done)

    expect(audited('encryption_key_rotation_table_exhausted')).to be_empty
  end

  it 'does not record a table exhausted after it was done' do
    state.finish_table!('web_hooks', :done)
    state.finish_table!('web_hooks', :exhausted)

    expect(audited('encryption_key_rotation_table_exhausted')).to be_empty
  end

  describe 'when the rotation completes' do
    before do
      state.complete!
      state.complete!
      build_state('rotation').complete!
    end

    it_behaves_like 'an instance audit event', 'encryption_key_rotation_completed',
      'Encryption key rotation completed'
  end

  context 'with an instance streaming destination' do
    before do
      stub_licensed_features(admin_audit_log: true, external_audit_events: true)
      create(:audit_events_instance_external_streaming_destination)
      state.record_first_seen!
    end

    it_behaves_like 'sends correct event type in audit event stream' do
      subject { state.finish_table!('web_hooks', :exhausted) }

      let(:event_type) { 'encryption_key_rotation_table_exhausted' }
    end

    it_behaves_like 'sends correct event type in audit event stream' do
      subject { state.complete! }

      let(:event_type) { 'encryption_key_rotation_completed' }
    end

    it_behaves_like 'sends correct event type in audit event stream' do
      subject { build_state('other rotation').record_first_seen! }

      let(:event_type) { 'encryption_key_rotation_started' }
    end
  end

  context 'when the audit write fails' do
    let(:error) { StandardError.new('audit failed') }

    before do
      allow(::Gitlab::Audit::Auditor).to receive(:audit).and_raise(error)
      allow(::Gitlab::ErrorTracking).to receive(:track_exception)
    end

    it 'tracks the error and records the transition', :aggregate_failures do
      expect(state.record_first_seen!).to be_within(1.second).of(Time.current)
      expect(state.complete!).to be(true)

      expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
        .with(error, audit_operation: 'encryption_key_rotation_started', key_family: 'db_key_base',
          rotation_id: 'rotation')
      expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
        .with(error, audit_operation: 'encryption_key_rotation_completed', key_family: 'db_key_base',
          rotation_id: 'rotation')
      expect(build_state('rotation')).to be_completed
    end
  end

  context 'without a license for audit events' do
    before do
      stub_licensed_features(admin_audit_log: false, extended_audit_events: false, audit_events: false)
    end

    it 'records no event' do
      state.record_first_seen!
      state.finish_table!('web_hooks', :exhausted)
      state.complete!

      expect(::AuditEvents::InstanceAuditEvent.count).to eq(0)
    end
  end
end
