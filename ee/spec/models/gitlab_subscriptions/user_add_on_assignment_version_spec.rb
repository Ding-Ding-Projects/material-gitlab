# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::UserAddOnAssignmentVersion, feature_category: :seat_cost_management do
  it "includes PaperTrail::VersionConcern" do
    expect(described_class).to include(PaperTrail::VersionConcern)
  end

  it "includes EachBatch" do
    expect(described_class).to include(EachBatch)
  end

  describe 'auditing new versions' do
    let_it_be(:author) { create(:user) }
    let_it_be(:user) { create(:user) }
    let_it_be(:purchase) { create(:gitlab_subscription_add_on_purchase) }
    let(:whodunnit) { author.id.to_s }
    let(:assignment) do
      build(:gitlab_subscription_user_add_on_assignment, user: user, add_on_purchase: purchase)
    end

    let(:audit_event_class) { AuditEvents::GroupAuditEvent }

    subject(:assign_seat) do
      PaperTrail.request(whodunnit: whodunnit) { assignment.save! }
    end

    before do
      stub_licensed_features(audit_events: true, admin_audit_log: true)
    end

    it 'persists a normal audit event with the version data and original author' do
      expect { assign_seat }
        .to change { described_class.count }.by(1)
        .and change { audit_event_class.count }.by(1)

      version = assignment.versions.last
      audit_event = audit_event_class.order(:id).last
      expect(audit_event).to have_attributes(author_id: author.id, entity_id: purchase.namespace_id,
        created_at: version.created_at)
      expect(audit_event.details).to include(
        event_name: 'duo_seat_assigned',
        assignment_version_id: version.id, assignment_id: assignment.id,
        add_on_purchase_id: purchase.id, user_id: user.id,
        add_on_name: 'code_suggestions', system_event: false,
        target_id: user.id, target_type: 'User', target_details: user.name
      )
    end

    it 'audits a destroy version after the assignment has been removed' do
      assign_seat

      expect { PaperTrail.request(whodunnit: whodunnit) { assignment.destroy! } }
        .to change { audit_event_class.count }.by(1)

      version = assignment.versions.last
      details = audit_event_class.order(:id).last.details
      expect(details.keys).not_to include(:item_type, :whodunnit, :namespace_path, :object, :event)
      expect(details).to include(
        event_name: 'duo_seat_unassigned', custom_message: 'Unassigned GitLab Duo Pro seat',
        assignment_version_id: version.id, target_id: user.id
      )
    end

    it 'keeps update versions in the history without auditing them' do
      assign_seat

      expect { assignment.paper_trail.save_with_version }
        .to change { described_class.where(item_id: assignment.id, event: 'update').count }.by(1)
        .and not_change { audit_event_class.count }
    end

    it 'audits explicit PaperTrail records used by bulk assignment' do
      assign_seat

      expect { assignment.paper_trail.record_create }
        .to change { described_class.count }.by(1)
        .and change { audit_event_class.count }.by(1)
    end

    it 'raises unexpected audit errors in the test environment' do
      allow(::Gitlab::Audit::Auditor).to receive(:audit).and_raise(ArgumentError, 'invalid audit event')

      expect { assign_seat }.to raise_error(ArgumentError, 'invalid audit event')
    end

    it 'reports a failed removal audit and continues auditing the other removals in production' do
      assign_seat
      other_assignment = create(:gitlab_subscription_user_add_on_assignment, add_on_purchase: purchase)
      error = StandardError.new('audit failed')
      allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
      allow(::Gitlab::Audit::Auditor).to receive(:audit)
        .with(hash_including(additional_details: hash_including(assignment_id: assignment.id))).and_raise(error)
      allow(::Gitlab::ErrorTracking).to receive(:should_raise_for_dev?).and_return(false)
      allow(::Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).and_call_original

      expect do
        described_class.transaction do
          assignment.destroy!
          other_assignment.destroy!
        end
      end.to change { described_class.where(event: 'destroy').count }.by(2)
        .and change { audit_event_class.count }.by(1)

      failed_version = described_class.find_by!(item_id: assignment.id, event: 'destroy')
      expect(::Gitlab::ErrorTracking).to have_received(:track_and_raise_for_dev_exception)
        .with(error, assignment_version_id: failed_version.id)
      expect(audit_event_class.order(:id).last.details).to include(assignment_id: other_assignment.id,
        event_name: 'duo_seat_unassigned')
    end

    it 'does not audit a rolled-back version' do
      expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

      described_class.transaction(requires_new: true) do
        assign_seat
        raise ActiveRecord::Rollback
      end

      expect(assignment.versions).to be_empty
    end

    it 'does not re-audit an existing version when its metadata changes' do
      assign_seat

      expect { assignment.versions.last.update!(whodunnit: nil) }
        .not_to change { audit_event_class.count }
    end

    it 'preserves version history when audit events are not licensed' do
      stub_licensed_features(audit_events: false, admin_audit_log: false, extended_audit_events: false)

      expect { assign_seat }
        .to change { described_class.count }.by(1)
        .and not_change { audit_event_class.count }
    end

    it 'reloads the group in a new request store' do
      Gitlab::SafeRequestStore.ensure_request_store { assign_seat }

      control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
        Gitlab::SafeRequestStore.ensure_request_store { assignment.paper_trail.record_create }
      end

      expect(control.log.grep(/FROM "namespaces"/).size).to eq(1)
    end

    context 'with request-local scope caching', :request_store do
      it 'keeps audit events for different groups separate' do
        assign_seat
        other_purchase = create(:gitlab_subscription_add_on_purchase)

        create(:gitlab_subscription_user_add_on_assignment, user: user, add_on_purchase: other_purchase)

        expect(audit_event_class.order(:id).last.entity_id).to eq(other_purchase.namespace_id)
      end

      it 'does not reuse a cached group for a different organization' do
        assign_seat
        other_organization = create(:organization)
        attributes = assignment.versions.last.attributes.except('id')
          .merge('organization_id' => other_organization.id)

        expect { described_class.create!(attributes) }.not_to change { audit_event_class.count }
      end
    end

    context 'when an administrator is impersonating the request user' do
      let(:admin) { create(:admin) }
      let(:request_user) { User.find(author.id).tap { |account| account.impersonator = admin } }

      before do
        allow(::Current).to receive(:organization_resolver)
          .and_return(Gitlab::Current::Organization.new(user: request_user))
      end

      it 'keeps the effective author and names the impersonating administrator in the message' do
        assign_seat

        event = audit_event_class.order(:id).last
        expect(event.author_id).to eq(author.id)
        expect(event.details[:custom_message]).to eq("Assigned GitLab Duo Pro seat (by #{admin.name})")
      end

      context 'when the version records a different author' do
        let(:whodunnit) { user.id.to_s }

        it 'uses the recorded author without attaching the request impersonator' do
          assign_seat

          event = audit_event_class.order(:id).last
          expect(event.author_id).to eq(user.id)
          expect(event.details[:custom_message]).to eq('Assigned GitLab Duo Pro seat')
        end
      end
    end

    context 'without a recorded author' do
      let(:whodunnit) { nil }

      it 'identifies an automatic seat change as a system job', :aggregate_failures do
        assign_seat

        event = audit_event_class.order(:id).last
        expect(event.author_id).to eq(::Gitlab::Audit::NullAuthor::UNAUTHENTICATED_AUTHOR_ID)
        expect(event.details).to include(author_name: '(System)', system_event: true)
        expect(event.present.action).to eq('Assigned GitLab Duo Pro seat via system job')
      end
    end

    context 'with a textual author' do
      let(:whodunnit) { "#{author.id}-automation" }

      it 'preserves the text without treating its numeric prefix as a user ID' do
        assign_seat

        expect(audit_event_class.order(:id).last.details).to include(author_name: whodunnit)
        expect(audit_event_class.order(:id).last.author_id).to eq(::Gitlab::Audit::NullAuthor::UNKNOWN_USER_AUTHOR_ID)
      end
    end

    context 'with a deleted author' do
      let(:whodunnit) { non_existing_record_id.to_s }

      it 'retains the recorded author ID' do
        assign_seat

        expect(audit_event_class.order(:id).last).to have_attributes(author_id: whodunnit.to_i)
        expect(audit_event_class.order(:id).last.details).to include(author_name: 'Deleted user')
      end
    end

    context 'for an instance purchase' do
      let_it_be(:purchase) { create(:gitlab_subscription_add_on_purchase, :self_managed) }
      let(:audit_event_class) { AuditEvents::InstanceAuditEvent }

      it 'persists an instance audit event' do
        expect { assign_seat }.to change { audit_event_class.count }.by(1)

        expect(audit_event_class.order(:id).last).to have_attributes(entity_type: 'Gitlab::Audit::InstanceScope')
      end
    end

    [:duo_core, :secrets_manager].each do |add_on|
      context "for the #{add_on} add-on" do
        let_it_be(:purchase) { create(:gitlab_subscription_add_on_purchase, add_on) }

        it 'retains the version without creating a Duo seat audit event' do
          expect { assign_seat }
            .to change { described_class.count }.by(1)
            .and not_change { audit_event_class.count }
        end
      end
    end

    it 'preserves versions with missing add-on metadata without creating an audit event' do
      assign_seat
      attributes = assignment.versions.last.attributes.except('id').merge('add_on_name' => nil)

      expect { described_class.create!(attributes) }
        .to change { described_class.count }.by(1)
        .and not_change { audit_event_class.count }
    end

    it 'does not attribute a missing group to the instance' do
      assign_seat
      attributes = assignment.versions.last.attributes.except('id')
        .merge('namespace_path' => "#{non_existing_record_id}/")

      expect { described_class.create!(attributes) }
        .not_to change { AuditEvents::InstanceAuditEvent.count + AuditEvents::GroupAuditEvent.count }
    end

    it 'retains the target ID in the details when the user no longer exists' do
      assign_seat
      attributes = assignment.versions.last.attributes.except('id')
        .merge('user_id' => non_existing_record_id)

      expect { described_class.create!(attributes) }.to change { audit_event_class.count }.by(1)

      expect(audit_event_class.order(:id).last.details).to include(
        user_id: non_existing_record_id, target_details: "User #{non_existing_record_id}"
      )
    end
  end

  describe '.for_add_on_purchases' do
    let_it_be(:namespace_1) { create(:group) }
    let_it_be(:namespace_2) { create(:group) }
    let_it_be(:add_on_1) { create(:gitlab_subscription_add_on, :duo_pro) }
    let_it_be(:add_on_2) { create(:gitlab_subscription_add_on, :duo_enterprise) }
    let_it_be(:add_on_purchase_1) do
      create(:gitlab_subscription_add_on_purchase, :active, add_on: add_on_1, namespace: namespace_1)
    end

    let_it_be(:add_on_purchase_2) do
      create(:gitlab_subscription_add_on_purchase, :active, add_on: add_on_2, namespace: namespace_2)
    end

    let_it_be(:user_1) { create(:user) }
    let_it_be(:user_2) { create(:user) }

    let_it_be(:assignment_1) do
      create(:gitlab_subscription_user_add_on_assignment, user: user_1, add_on_purchase: add_on_purchase_1)
    end

    let_it_be(:assignment_2) do
      create(:gitlab_subscription_user_add_on_assignment, user: user_2, add_on_purchase: add_on_purchase_2)
    end

    it 'returns versions for the specified add-on purchases' do
      versions = described_class.for_add_on_purchases(
        GitlabSubscriptions::AddOnPurchase.where(id: add_on_purchase_1.id))

      expect(versions.pluck(:purchase_id)).to contain_exactly(add_on_purchase_1.id)
    end

    it 'returns versions for multiple add-on purchases' do
      versions = described_class.for_add_on_purchases(
        GitlabSubscriptions::AddOnPurchase.where(id: [add_on_purchase_1.id, add_on_purchase_2.id]))

      expect(versions.pluck(:purchase_id)).to contain_exactly(add_on_purchase_1.id, add_on_purchase_2.id)
    end

    it 'returns empty relation when no matching purchases' do
      versions = described_class.for_add_on_purchases(
        GitlabSubscriptions::AddOnPurchase.where(id: non_existing_record_id))

      expect(versions).to be_empty
    end
  end
end
