# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Helpers::PerformanceBarHelpers, feature_category: :scalability do
  let(:helper_class) do
    Class.new do
      include API::Helpers::PerformanceBarHelpers

      def find_user_from_sources; end
    end
  end

  subject(:helper) { helper_class.new }

  describe '#perf_bar_allowed_for_user?' do
    let(:user) { build_stubbed(:user) }

    it 'asks the performance bar about the user it finds' do
      allow(helper).to receive(:find_user_from_sources).and_return(user)
      allow(Gitlab::PerformanceBar).to receive(:allowed_for_user?).with(user).and_return(true)

      expect(helper.perf_bar_allowed_for_user?).to be(true)
    end

    where(:error) do
      [
        Gitlab::Auth::TokenNotFoundError,
        Gitlab::Auth::UnauthorizedError
      ]
    end

    with_them do
      it 'returns false when finding the user raises' do
        allow(helper).to receive(:find_user_from_sources).and_raise(error)

        expect(helper.perf_bar_allowed_for_user?).to be(false)
      end
    end
  end
end
