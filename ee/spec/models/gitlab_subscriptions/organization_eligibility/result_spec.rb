# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::OrganizationEligibility::Result, feature_category: :organization do
  def result(eligible: false, reason: nil, unavailable: false, cached: false)
    described_class.new(namespace_id: 1, eligible: eligible, reason: reason, sold_to_contact: nil,
      unavailable: unavailable, cached: cached)
  end

  describe '.unavailable' do
    subject(:eligibility) { described_class.unavailable(1) }

    it 'returns a result that allows nothing', :aggregate_failures do
      expect(eligibility).to have_attributes(namespace_id: 1, eligible: false, reason: nil, sold_to_contact: nil)
      expect(eligibility).to be_unavailable
      expect(eligibility).not_to be_cached
      expect(eligibility.automatic_link?).to be(false)
      expect(eligibility.self_serve_link?).to be(false)
    end
  end

  describe '#cached?' do
    it 'tells a cached result from a fresh one', :aggregate_failures do
      expect(result(cached: true)).to be_cached
      expect(result(cached: false)).not_to be_cached
    end
  end

  describe '#automatic_link? and #self_serve_link?' do
    using RSpec::Parameterized::TableSyntax

    where(:eligible, :reason, :automatic_link, :self_serve_link) do
      true  | nil                                       | true  | true
      false | 'no_active_subscription'                  | false | true
      false | 'multiple_billing_accounts'               | false | false
      false | 'billing_account_licenses_other_entities' | false | false
      false | 'shared_email_domain'                     | false | false
      false | 'unknown_reason'                          | false | false
      false | nil                                       | false | false
    end

    with_them do
      subject(:eligibility) { result(eligible: eligible, reason: reason) }

      it 'applies the rules', :aggregate_failures do
        expect(eligibility.automatic_link?).to be(automatic_link)
        expect(eligibility.self_serve_link?).to be(self_serve_link)
        expect(eligibility).not_to be_unavailable
      end
    end
  end
end
