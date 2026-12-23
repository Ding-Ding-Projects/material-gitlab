# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Notifications::MobilePush::SendWidgetReloadService, feature_category: :mobile do
  let_it_be(:user) { create(:user) }

  let(:client) { instance_double(::Gitlab::MobilePush::ApnsClient, close: nil) }
  let(:counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

  before do
    allow(::Gitlab::MobilePush::ApnsClient).to receive(:new).and_return(client)
    allow(Gitlab::Metrics).to receive(:counter).and_call_original
    allow(Gitlab::Metrics).to receive(:counter)
      .with(:mobile_push_widget_reloads_total, anything)
      .and_return(counter)
  end

  describe '#execute' do
    it 'skips a user who no longer exists' do
      expect(client).not_to receive(:push)

      described_class.new(non_existing_record_id).execute

      expect(counter).to have_received(:increment).with(result: 'skipped_user_inactive')
    end

    it 'does not push to a blocked user' do
      blocked = create(:user, :blocked)
      create(:mobile_device_push_subscription, :widgets, user: blocked)

      expect(client).not_to receive(:push)

      described_class.new(blocked.id).execute

      expect(counter).to have_received(:increment).with(result: 'skipped_user_inactive')
    end

    it 'skips a user who registered only a phone' do
      create(:mobile_device_push_subscription, user: user)

      expect(client).not_to receive(:push)

      response = described_class.new(user.id).execute

      expect(response.payload).to eq(
        subscription_count: 0, results: { 'skipped_no_subscription' => 1 }, apns_results: {}
      )
    end

    context 'with widget push tokens' do
      let_it_be(:phone) { create(:mobile_device_push_subscription, user: user) }
      let_it_be(:widgets) { create_list(:mobile_device_push_subscription, 2, :widgets, user: user) }

      it 'sends the reload payload to the widget push tokens only' do
        pushed = []
        allow(client).to receive(:push) do |subscription, payload|
          pushed << [subscription, payload]
          :delivered
        end

        response = described_class.new(user.id).execute

        expect(pushed.map(&:first)).to match_array(widgets)
        expect(pushed.map(&:last)).to all(be_a(::Gitlab::MobilePush::WidgetReloadPayload))
        expect(response.payload).to eq(
          subscription_count: 2, results: { 'delivered' => 1 }, apns_results: { 'delivered' => 2 }
        )
        expect(client).to have_received(:close)
      end

      it 'deletes a token APNs reports dead and keeps the phone' do
        allow(client).to receive(:push).and_return(:bad_token)

        expect { described_class.new(user.id).execute }
          .to change { user.mobile_device_push_subscriptions.widgets_kind.count }.from(2).to(0)

        expect(phone.reload).to be_persisted
      end
    end
  end
end
