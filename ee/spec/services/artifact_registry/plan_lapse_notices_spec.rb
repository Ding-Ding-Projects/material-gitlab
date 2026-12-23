# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::PlanLapseNotices, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:organization) { create(:organization) }
  let_it_be(:mapping) { create(:artifact_registry_namespace_mapping, organization: organization) }
  let_it_be(:owner) { create(:user) }
  let_it_be(:second_owner) { create(:user) }

  let(:payer) { create(:group, organization: organization) }
  let(:logger) { instance_double(ArtifactRegistry::Logger, info: nil, warn: nil, error: nil) }
  let(:suspension_date) { 14.days.from_now.to_date }
  let(:enqueue_failures) { {} }
  let(:notices) { described_class.new }

  before do
    allow(ArtifactRegistry::Logger).to receive(:build).and_return(logger)
  end

  # @note The notices take no input, so the mapping, the status and the payer go to the send methods.
  def send_lapse(payer, status: 'active')
    notices.send_lapse(mapping: mapping, status: status, payer: payer, suspension_date: suspension_date)
  end

  def send_suspension(payer, status: 'active')
    notices.send_suspension(mapping: mapping, status: status, payer: payer)
  end

  def send_both_notices(payer)
    send_lapse(payer)
    send_suspension(payer)
  end

  # @note Each mail is its argument list. The matcher allows no other mail of the kind, so with no mail it
  #   expects none.
  def enqueue_lapse_mails(*mails)
    enqueue_notice_mails(:artifact_registry_plan_lapsed_email, mails)
  end

  def enqueue_suspension_mails(*mails)
    enqueue_notice_mails(:artifact_registry_suspended_email, mails)
  end

  def enqueue_notice_mails(method, mails)
    mails.tally.reduce(have_enqueued_mail(Notify, method).exactly(mails.size).times) do |matcher, (args, count)|
      matcher.and(have_enqueued_mail(Notify, method).with(*args).exactly(count).times)
    end
  end

  def owned_by(group, *owners)
    owners.each { |user| group.add_owner(user) }

    group
  end

  # @note enqueue_failures maps a recipient's user ID to the error the enqueue raises, or to false for a job
  #   the queue refuses. Every other recipient's mail is queued.
  def stub_enqueue_failures
    %i[artifact_registry_plan_lapsed_email artifact_registry_suspended_email].each do |method|
      allow(Notify).to receive(method).and_wrap_original do |original, organization_id, user_id, *rest|
        next original.call(organization_id, user_id, *rest) unless enqueue_failures.key?(user_id)

        failure = enqueue_failures[user_id]
        delivery = instance_double(ActionMailer::MessageDelivery)
        allow(delivery).to receive(:deliver_later) do
          raise failure if failure

          false
        end
        delivery
      end
    end
  end

  def failed_notice_log(notice, recipient, error_message)
    hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
      ar_namespace_id: mapping.ar_namespace_id, notice: notice, recipient_user_id: recipient.id,
      Labkit::Fields::ERROR_MESSAGE => error_message)
  end

  describe '.sends_notice_email?' do
    where(:status, :expected) do
      'deleted'  | false
      'purged'   | false
      'active'   | true
      'suspended' | true
    end

    with_them do
      it { expect(described_class.sends_notice_email?(status)).to be(expected) }
    end
  end

  describe 'the instance administrators' do
    it 'reads the active human administrators only, and sends the notice to them' do
      admin, second_admin = create_list(:admin, 2)
      create(:admin, :blocked)
      create(:admin, :deactivated)
      create(:admin, :service_user)
      create(:admin, :project_bot)
      create(:admin, :service_account)
      create(:user)

      expect { send_lapse(nil) }.to enqueue_lapse_mails(
        [organization.id, admin.id, suspension_date, nil],
        [organization.id, second_admin.id, suspension_date, nil]
      )
    end
  end

  describe '#send_lapse' do
    context 'with a payer group, on GitLab.com' do
      it 'reads no instance administrators' do
        owned_by(payer, owner)
        allow(notices).to receive(:instance_administrator_ids).and_call_original

        send_lapse(payer)

        expect(notices).not_to have_received(:instance_administrator_ids)
      end

      it 'queues the lapse email with the suspension date to each owner of the group, and returns true',
        :aggregate_failures do
        owned_by(payer, owner, second_owner)

        result = nil
        expect { result = send_lapse(payer) }.to enqueue_lapse_mails(
          [organization.id, owner.id, suspension_date, payer.id],
          [organization.id, second_owner.id, suspension_date, payer.id]
        )
        expect(result).to be(true)
      end

      it 'queues no email to a blocked or deactivated owner, a maintainer or a subgroup owner' do
        blocked_owner, deactivated_owner, maintainer, subgroup_owner = create_list(:user, 4)
        owned_by(payer, owner, blocked_owner, deactivated_owner)
        payer.add_maintainer(maintainer)
        create(:group, parent: payer).add_owner(subgroup_owner)
        blocked_owner.block!
        deactivated_owner.deactivate!

        expect { send_lapse(payer) }
          .to enqueue_lapse_mails([organization.id, owner.id, suspension_date, payer.id])
      end

      it 'queues no email to an owner whose membership is awaiting' do
        owned_by(payer, owner)
        create(:group_member, :owner, :awaiting, group: payer, user: second_owner)

        expect { send_lapse(payer) }
          .to enqueue_lapse_mails([organization.id, owner.id, suspension_date, payer.id])
      end

      it 'queues no email to an owner whose membership expired' do
        owned_by(payer, owner)
        payer.add_owner(second_owner).update_column(:expires_at, 1.day.ago.to_date)

        expect { send_lapse(payer) }
          .to enqueue_lapse_mails([organization.id, owner.id, suspension_date, payer.id])
      end

      it 'queues no email to a service user that owns the group' do
        owned_by(payer, owner, create(:user, :service_user))

        expect { send_lapse(payer) }
          .to enqueue_lapse_mails([organization.id, owner.id, suspension_date, payer.id])
      end

      it 'queues no email to a project bot or a service account that owns the group' do
        owned_by(payer, owner, create(:user, :project_bot), create(:user, :service_account))

        expect { send_lapse(payer) }
          .to enqueue_lapse_mails([organization.id, owner.id, suspension_date, payer.id])
      end
    end

    context 'with no payer group, on Self-Managed and Dedicated' do
      it 'queues the lapse email with no group to each active administrator, and returns true',
        :aggregate_failures do
        admin, second_admin = create_list(:admin, 2)
        create(:admin, :blocked)
        create(:admin, :deactivated)
        create(:user)

        result = nil
        expect { result = send_lapse(nil) }.to enqueue_lapse_mails(
          [organization.id, admin.id, suspension_date, nil],
          [organization.id, second_admin.id, suspension_date, nil]
        )
        expect(result).to be(true)
      end

      it 'queues no email to a service user that is an administrator' do
        admin = create(:admin)
        create(:admin, :service_user)

        expect { send_lapse(nil) }
          .to enqueue_lapse_mails([organization.id, admin.id, suspension_date, nil])
      end

      it 'queues no email to a project bot or a service account that is an administrator' do
        admin = create(:admin)
        create(:admin, :project_bot)
        create(:admin, :service_account)

        expect { send_lapse(nil) }
          .to enqueue_lapse_mails([organization.id, admin.id, suspension_date, nil])
      end

      it 'reads the administrators once for two notices of the same run', :aggregate_failures do
        admin = create(:admin)

        recorder = nil
        expect { recorder = ActiveRecord::QueryRecorder.new { send_both_notices(nil) } }
          .to enqueue_lapse_mails([organization.id, admin.id, suspension_date, nil])
          .and enqueue_suspension_mails([organization.id, admin.id, nil])
        expect(recorder.log.count { |query| query.include?('FROM "users"') }).to eq(1)
      end
    end

    context 'when every owner is blocked or deactivated' do
      it 'queues no email, counts the notice as sent, and counts the namespace', :aggregate_failures do
        blocked_owner, deactivated_owner = create_list(:user, 2)
        owned_by(payer, blocked_owner, deactivated_owner)
        blocked_owner.block!
        deactivated_owner.deactivate!

        result = nil
        expect { result = send_lapse(payer) }.not_to have_enqueued_mail
        expect(result).to be(true)
        expect(notices.counts).to include(notice_without_recipients: 1)
      end
    end

    context 'when every recipient is skipped' do
      it 'queues no email, counts the notice as sent, and counts the namespace', :aggregate_failures do
        create(:group_member, :owner, :awaiting, group: payer, user: owner)
        payer.add_owner(second_owner).update_column(:expires_at, 1.day.ago.to_date)
        owned_by(payer, create(:user, :service_user))

        result = nil
        expect { result = send_lapse(payer) }.not_to have_enqueued_mail
        expect(result).to be(true)
        expect(notices.counts).to include(notice_without_recipients: 1)
      end
    end

    context 'when the namespace is deleted or purged' do
      where(:status) { %w[deleted purged] }

      with_them do
        it 'queues no email and counts the notice as sent', :aggregate_failures do
          owned_by(payer, owner)

          result = nil
          expect { result = send_lapse(payer, status: status) }
            .not_to have_enqueued_mail
          expect(result).to be(true)
          expect(notices.counts).to include(notice_without_recipients: 0)
        end
      end
    end

    describe 'an email that fails to queue' do
      before do
        stub_enqueue_failures
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      where(:case_name, :error_class, :error_message) do
        'the enqueue raises'            | RedisClient::CannotConnectError | 'queue unavailable'
        'the connection pool times out' | ConnectionPool::TimeoutError    | 'Waited 1 sec'
        'the enqueue returns false'     | nil                             | 'the queue refused the mail delivery job'
      end

      with_them do
        let(:enqueue_failure) { error_class&.new(error_message) || false }

        it 'counts the notice as sent when it queues for one owner and fails for another, and logs and counts ' \
          'the failed owner', :aggregate_failures do
          owned_by(payer, owner, second_owner)
          enqueue_failures[second_owner.id] = enqueue_failure

          result = nil
          expect { result = send_lapse(payer) }
            .to enqueue_lapse_mails([organization.id, owner.id, suspension_date, payer.id])
          expect(result).to be(true)
          expect(notices.counts).to include(failed_notice_email: 1)
          expect(logger).to have_received(:warn).with(failed_notice_log(:lapse, second_owner, error_message))
        end

        it 'does not count the notice as sent when it fails for every owner, and logs and counts each',
          :aggregate_failures do
          owned_by(payer, owner, second_owner)
          enqueue_failures.merge!(owner.id => enqueue_failure, second_owner.id => enqueue_failure)

          result = nil
          expect { result = send_lapse(payer) }.not_to have_enqueued_mail
          expect(result).to be(false)
          expect(notices.counts).to include(failed_notice_email: 2)

          [owner, second_owner].each do |recipient|
            expect(logger).to have_received(:warn).with(failed_notice_log(:lapse, recipient, error_message)).once
          end
        end
      end
    end

    describe 'the error tracking of an email that fails to queue' do
      before do
        stub_enqueue_failures
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      where(:case_name, :error_class) do
        'the enqueue raises'            | RedisClient::CannotConnectError
        'the connection pool times out' | ConnectionPool::TimeoutError
      end

      with_them do
        it 'tracks the exception with the organization, the failed owner and the lapse notice' do
          owned_by(payer, owner, second_owner)
          enqueue_failures[second_owner.id] = error_class.new('queue unavailable')

          send_lapse(payer)

          expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(
            an_instance_of(error_class),
            hash_including(Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
              ar_namespace_id: mapping.ar_namespace_id, recipient_user_id: second_owner.id, notice: :lapse)
          ).once
        end
      end

      it 'tracks no exception when the queue refuses the mail delivery job' do
        owned_by(payer, owner, second_owner)
        enqueue_failures[second_owner.id] = false

        send_lapse(payer)

        expect(Gitlab::ErrorTracking).not_to have_received(:track_exception)
      end
    end
  end

  describe '#send_suspension' do
    it 'queues the suspension email to each owner of the group, and returns true', :aggregate_failures do
      owned_by(payer, owner, second_owner)

      result = nil
      expect { result = send_suspension(payer) }.to enqueue_suspension_mails(
        [organization.id, owner.id, payer.id], [organization.id, second_owner.id, payer.id]
      )
      expect(result).to be(true)
    end

    it 'queues no email to an owner whose membership is awaiting or expired, a service user, a project bot ' \
      'or a service account' do
      owned_by(payer, owner)
      create(:group_member, :owner, :awaiting, group: payer, user: second_owner)
      payer.add_owner(create(:user)).update_column(:expires_at, 1.day.ago.to_date)
      owned_by(payer, create(:user, :service_user), create(:user, :project_bot), create(:user, :service_account))

      expect { send_suspension(payer) }
        .to enqueue_suspension_mails([organization.id, owner.id, payer.id])
    end

    it 'queues the suspension email with no group to each active human administrator', :aggregate_failures do
      admin = create(:admin)
      create(:admin, :service_user)
      create(:admin, :project_bot)
      create(:admin, :blocked)

      result = nil
      expect { result = send_suspension(nil) }
        .to enqueue_suspension_mails([organization.id, admin.id, nil])
      expect(result).to be(true)
    end

    it 'queues no email, counts the notice as sent, and counts the namespace when every recipient is skipped',
      :aggregate_failures do
      create(:group_member, :owner, :awaiting, group: payer, user: owner)

      result = nil
      expect { result = send_suspension(payer) }.not_to have_enqueued_mail
      expect(result).to be(true)
      expect(notices.counts).to include(notice_without_recipients: 1)
    end

    it 'counts the notice as sent when it queues for one owner and fails for another, and logs and counts the ' \
      'failed owner', :aggregate_failures do
      stub_enqueue_failures
      allow(Gitlab::ErrorTracking).to receive(:track_exception)
      owned_by(payer, owner, second_owner)
      enqueue_failures[second_owner.id] = RedisClient::CannotConnectError.new('queue unavailable')

      result = nil
      expect { result = send_suspension(payer) }
        .to enqueue_suspension_mails([organization.id, owner.id, payer.id])
      expect(result).to be(true)
      expect(notices.counts).to include(failed_notice_email: 1)
      expect(logger).to have_received(:warn).with(failed_notice_log(:suspension, second_owner, 'queue unavailable'))
    end

    it 'does not count the notice as sent when it fails for every owner, and tracks each failure with the ' \
      'suspension notice', :aggregate_failures do
      stub_enqueue_failures
      allow(Gitlab::ErrorTracking).to receive(:track_exception)
      owned_by(payer, owner, second_owner)
      failure = RedisClient::CannotConnectError.new('queue unavailable')
      enqueue_failures.merge!(owner.id => failure, second_owner.id => failure)

      result = nil
      expect { result = send_suspension(payer) }.not_to have_enqueued_mail
      expect(result).to be(false)
      expect(notices.counts).to include(failed_notice_email: 2)

      [owner, second_owner].each do |recipient|
        expect(logger).to have_received(:warn).with(failed_notice_log(:suspension, recipient, 'queue unavailable'))
        expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(
          failure,
          hash_including(ar_namespace_id: mapping.ar_namespace_id, recipient_user_id: recipient.id,
            notice: :suspension)
        )
      end
    end
  end
end
