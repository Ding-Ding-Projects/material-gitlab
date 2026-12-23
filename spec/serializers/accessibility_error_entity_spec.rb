# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AccessibilityErrorEntity do
  let(:entity) { described_class.new(accessibility_error) }

  describe '#as_json' do
    subject(:json) { entity.as_json }

    context 'when accessibility contains an error' do
      let(:accessibility_error) do
        {
          code: "WCAG2AA.Principle4.Guideline4_1.4_1_2.H91.A.NoContent",
          type: "error",
          typeCode: 1,
          message: "Anchor element found with a valid href attribute, but no link content has been supplied.",
          context: "<a href=\"/\" class=\"navbar-brand animated\"><svg height=\"36\" viewBox=\"0 0 1...</a>",
          selector: "#main-nav > div:nth-child(1) > a",
          runner: "htmlcs",
          runnerExtras: {}
        }
      end

      it 'contains correct accessibility error details', :aggregate_failures do
        expect(json[:code]).to eq("WCAG2AA.Principle4.Guideline4_1.4_1_2.H91.A.NoContent")
        expect(json[:type]).to eq("error")
        expect(json[:type_code]).to eq(1)
        expect(json[:message]).to eq("Anchor element found with a valid href attribute, but no link content has been supplied.")
        expect(json[:context]).to eq("<a href=\"/\" class=\"navbar-brand animated\"><svg height=\"36\" viewBox=\"0 0 1...</a>")
        expect(json[:selector]).to eq("#main-nav > div:nth-child(1) > a")
        expect(json[:runner]).to eq("htmlcs")
        expect(json[:runner_extras]).to be_empty
      end
    end
  end
end
