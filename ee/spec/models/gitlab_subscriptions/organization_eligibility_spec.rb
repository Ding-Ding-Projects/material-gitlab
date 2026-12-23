# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::OrganizationEligibility, :saas, feature_category: :organization do
  include StubRequests

  let(:url) do
    "#{::Gitlab::Routing.url_helpers.subscription_portal_url}/api/v1/gitlab/organizations/namespaces_eligibility"
  end

  def entry(id, eligible: false, reason: nil, sold_to_contact: nil)
    { id: id, eligible: eligible, disqualifying_reason: reason, sold_to_contact: sold_to_contact }
  end

  def stub_eligibility(namespace_ids, status: 200, body: nil)
    stub_full_request(url)
      .with(query: { namespace_ids: namespace_ids.map(&:to_s) })
      .to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  describe '.for_namespace_ids' do
    subject(:results) { described_class.for_namespace_ids(namespace_ids) }

    let(:namespace_ids) { [100, 101, 102, 103] }

    context 'when CustomersDot answers for every namespace' do
      before do
        stub_eligibility(namespace_ids, body: {
          results: [
            entry(100, eligible: true, sold_to_contact: 'person@example.com'),
            entry(101, reason: 'no_active_subscription'),
            entry(102, reason: 'multiple_billing_accounts'),
            entry(103, reason: 'billing_account_licenses_other_entities', sold_to_contact: 'other@example.com')
          ]
        })
      end

      it 'returns a result for every namespace, keyed by id' do
        expect(results.keys).to eq(namespace_ids)
        expect(results[100]).to have_attributes(
          namespace_id: 100, eligible: true, reason: nil, sold_to_contact: 'person@example.com', unavailable?: false
        )
        expect(results[103]).to have_attributes(
          namespace_id: 103, eligible: false, reason: 'billing_account_licenses_other_entities',
          sold_to_contact: 'other@example.com', unavailable?: false
        )
      end

      it 'applies the rules for each reason' do
        expect(results.transform_values(&:automatic_link?)).to eq(100 => true, 101 => false, 102 => false, 103 => false)
        expect(results.transform_values(&:self_serve_link?)).to eq(100 => true, 101 => true, 102 => false, 103 => false)
      end
    end

    context 'with cached answers', :use_clean_rails_memory_store_caching do
      let(:namespace_ids) { [100, 101] }
      let(:client) { ::Gitlab::SubscriptionPortal::Client }

      before do
        allow(client).to receive(:organization_namespaces_eligibility).and_call_original
        stub_eligibility(namespace_ids, body: {
          results: [
            entry(100, eligible: true, sold_to_contact: 'person@example.com'),
            entry(101, reason: 'multiple_billing_accounts')
          ]
        })
      end

      it 'does not ask CustomersDot again before the answers expire', :aggregate_failures do
        described_class.for_namespace_ids(namespace_ids)

        expect(results).to match(
          100 => have_attributes(eligible: true, reason: nil, sold_to_contact: nil, unavailable?: false),
          101 => have_attributes(eligible: false, reason: 'multiple_billing_accounts', unavailable?: false)
        )
        expect(client).to have_received(:organization_namespaces_eligibility).once
      end

      it 'asks again once the answers expire', :aggregate_failures do
        described_class.for_namespace_ids(namespace_ids)

        travel_to((described_class::CACHE_TTL + 1.minute).from_now) do
          expect(results[100]).to have_attributes(eligible: true, sold_to_contact: 'person@example.com')
        end

        expect(client).to have_received(:organization_namespaces_eligibility).twice
      end

      it 'asks CustomersDot only for the namespaces it has no answer for', :aggregate_failures do
        described_class.for_namespace_ids(namespace_ids)
        stub_eligibility([102], body: { results: [entry(102, reason: 'shared_email_domain')] })

        answers = described_class.for_namespace_ids([100, 101, 102])

        expect(answers.keys).to eq([100, 101, 102])
        expect(answers[102]).to have_attributes(reason: 'shared_email_domain')
        expect(client).to have_received(:organization_namespaces_eligibility)
          .with(hash_including(namespace_ids: [102])).once
      end

      it 'marks the results that come from the cache, which have no contact', :aggregate_failures do
        fetched = described_class.for_namespace_ids(namespace_ids)
        cached = described_class.for_namespace_ids(namespace_ids)

        expect(fetched[100]).not_to be_cached
        expect(fetched[100].sold_to_contact).to eq('person@example.com')
        expect(cached[100]).to be_cached
        expect(cached[100].sold_to_contact).to be_nil
      end

      it 'skips the cache with fresh, and refreshes the answers', :aggregate_failures do
        described_class.for_namespace_ids(namespace_ids)

        fresh_results = described_class.for_namespace_ids(namespace_ids, fresh: true)

        expect(fresh_results[100].sold_to_contact).to eq('person@example.com')
        expect(client).to have_received(:organization_namespaces_eligibility).twice

        results
        expect(client).to have_received(:organization_namespaces_eligibility).twice
      end

      context 'when CustomersDot cannot answer' do
        let(:namespace_ids) { [200] }

        before do
          stub_eligibility(namespace_ids, status: 500, body: {})
        end

        it 'does not remember the failure' do
          expect(results[200]).to be_unavailable

          stub_eligibility(namespace_ids, body: { results: [entry(200, eligible: true)] })

          expect(described_class.for_namespace_ids(namespace_ids)[200]).to be_automatic_link
        end
      end
    end

    context 'with request options' do
      let(:namespace_ids) { [100] }

      it 'passes them to the client' do
        expect(Gitlab::SubscriptionPortal::Client).to receive(:organization_namespaces_eligibility)
          .with(namespace_ids: [100], timeout: 1.second, max_retries: 0)
          .and_return({ success: true, data: { results: [entry(100, eligible: true)] } }.with_indifferent_access)

        expect(described_class.for_namespace_ids(namespace_ids, timeout: 1.second, max_retries: 0)[100])
          .to be_automatic_link
      end
    end

    context 'with more namespaces than fit in one request' do
      let(:namespace_ids) { [1, 2, 3] }

      before do
        stub_const("#{described_class}::BATCH_SIZE", 2)
      end

      it 'requests them in batches' do
        first_batch = stub_eligibility([1, 2], body: { results: [entry(1, eligible: true), entry(2, eligible: true)] })
        second_batch = stub_eligibility([3], body: { results: [entry(3, eligible: true)] })

        expect(results.keys).to eq(namespace_ids)
        expect(results.values).to all(be_automatic_link)
        expect(first_batch).to have_been_requested.once
        expect(second_batch).to have_been_requested.once
      end
    end

    context 'with duplicate ids' do
      let(:namespace_ids) { [100, 100] }

      it 'requests each id once' do
        stub_eligibility([100], body: { results: [entry(100, eligible: true)] })

        expect(results.keys).to eq([100])
      end
    end

    context 'with ids given as strings' do
      let(:namespace_ids) { %w[100] }

      it 'returns results keyed by integer id' do
        stub_eligibility([100], body: { results: [entry(100, eligible: true)] })

        expect(results.keys).to eq([100])
      end
    end

    context 'with blank or non-positive ids' do
      let(:namespace_ids) { [nil, '', 'abc', 0, -5, 100] }

      it 'drops them, so they cannot fail the batch', :aggregate_failures do
        stub_eligibility([100], body: { results: [entry(100, eligible: true)] })

        expect(results.keys).to eq([100])
        expect(results[100]).to be_automatic_link
      end
    end

    context 'without ids' do
      let(:namespace_ids) { [] }

      it 'returns no results and does not call CustomersDot' do
        expect(Gitlab::SubscriptionPortal::Client).not_to receive(:organization_namespaces_eligibility)

        expect(results).to eq({})
      end
    end

    context 'when CustomersDot omits a namespace' do
      let(:namespace_ids) { [100, 101] }

      before do
        stub_eligibility(namespace_ids, body: { results: [entry(100, eligible: true)] })
      end

      it 'returns an unavailable result for it and logs', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:warn).with({
          ::Labkit::Fields::CLASS_NAME => described_class.name,
          message: 'GitLab Customers App omitted namespaces from organization eligibility',
          namespace_ids: [101]
        })

        expect(results[100]).to be_automatic_link
        expect(results[101]).to be_unavailable
        expect(results[101]).not_to be_automatic_link
        expect(results[101]).not_to be_self_serve_link
      end
    end

    context 'when CustomersDot returns an entry that is not a hash' do
      let(:namespace_ids) { [100, 101] }

      before do
        stub_eligibility(namespace_ids, body: { results: [entry(100, eligible: true), 'unexpected'] })
      end

      it 'ignores it and treats the namespace as omitted', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:warn).with(hash_including(namespace_ids: [101]))

        expect(results[100]).to be_automatic_link
        expect(results[101]).to be_unavailable
      end
    end

    context 'when CustomersDot returns unknown reasons' do
      let(:namespace_ids) { [100, 101, 102] }

      before do
        stub_eligibility(namespace_ids, body: {
          results: [
            entry(100, reason: 'new_reason'),
            entry(101, reason: 'new_reason'),
            entry(102, eligible: true)
          ]
        })
      end

      it 'treats those namespaces as ineligible and logs once for the batch', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:warn).once.with({
          ::Labkit::Fields::CLASS_NAME => described_class.name,
          message: 'Unknown organization eligibility reason from GitLab Customers App',
          namespace_ids: [100, 101],
          disqualifying_reasons: ['new_reason']
        })

        expect(results[100]).to have_attributes(eligible: false, reason: 'new_reason', unavailable?: false)
        expect(results[100]).not_to be_automatic_link
        expect(results[100]).not_to be_self_serve_link
        expect(results[102]).to be_automatic_link
      end
    end

    context 'when CustomersDot marks a namespace ineligible without a reason' do
      let(:namespace_ids) { [100] }

      before do
        stub_eligibility(namespace_ids, body: { results: [entry(100)] })
      end

      it 'treats it as ineligible and logs', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:warn).with(hash_including(disqualifying_reasons: ['']))

        expect(results[100]).not_to be_automatic_link
        expect(results[100]).not_to be_self_serve_link
      end
    end

    context 'when CustomersDot cannot answer' do
      let(:namespace_ids) { [100, 101] }

      shared_examples 'an unavailable response' do
        it 'returns unavailable results for every namespace and logs', :aggregate_failures do
          expect(Gitlab::AppLogger).to receive(:warn).with({
            ::Labkit::Fields::CLASS_NAME => described_class.name,
            message: 'Unable to fetch organization eligibility from GitLab Customers App',
            namespace_ids: namespace_ids,
            ::Labkit::Fields::ERROR_MESSAGE => error_message
          })

          expect(results.keys).to eq(namespace_ids)
          expect(results.values).to all(be_unavailable)
          expect(results.values.map(&:self_serve_link?)).to all(be(false))
          expect(results.values.map(&:automatic_link?)).to all(be(false))
        end
      end

      context 'when CustomersDot rejects the request' do
        let(:error_message) { 'Namespace ids is invalid, Namespace ids is too long' }

        before do
          stub_eligibility(namespace_ids, status: 422,
            body: { errors: ['Namespace ids is invalid', 'Namespace ids is too long'] })
        end

        it_behaves_like 'an unavailable response'
      end

      context 'when CustomersDot errors' do
        let(:error_message) { 'HTTP status code: 500' }

        before do
          stub_eligibility(namespace_ids, status: 500, body: {})
        end

        it_behaves_like 'an unavailable response'
      end

      context 'when the request times out' do
        let(:error_message) { 'Our team has been notified. Please try again.' }

        before do
          stub_full_request(url).with(query: hash_including({})).to_timeout
        end

        it_behaves_like 'an unavailable response'
      end

      context 'when the response has no results' do
        let(:error_message) { nil }

        before do
          stub_eligibility(namespace_ids, body: {})
        end

        it_behaves_like 'an unavailable response'
      end

      context 'when the results are not a list' do
        let(:error_message) { nil }

        before do
          stub_eligibility(namespace_ids, body: { results: 'unexpected' })
        end

        it_behaves_like 'an unavailable response'
      end

      context 'when the data is not a hash' do
        let(:error_message) { nil }

        before do
          allow(Gitlab::SubscriptionPortal::Client).to receive(:organization_namespaces_eligibility)
            .and_return({ success: true, data: 'unexpected' }.with_indifferent_access)
        end

        it_behaves_like 'an unavailable response'
      end

      context 'when requests to CustomersDot are disabled' do
        let(:error_message) { 'Subscription portal requests disabled for non-SaaS.' }

        before do
          stub_saas_features(cdot_requests: false)
        end

        it_behaves_like 'an unavailable response'
      end
    end
  end
end
