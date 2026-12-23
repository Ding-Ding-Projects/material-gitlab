# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SpammableActions::AkismetMarkAsSpamAction do
  include AfterNextHelpers

  controller(ActionController::Base) do
    include SpammableActions::AkismetMarkAsSpamAction
  end

  let(:spammable) { instance_double(Issue, spammable_entity_type: 'issue') }
  let(:current_user) { create(:admin) }

  before do
    allow(Gitlab::Recaptcha).to receive(:load_configurations!).and_return(true)
    routes.draw { get 'mark_as_spam' => 'anonymous#mark_as_spam' }
    allow(controller).to receive(:current_user).and_return(current_user)
  end

  describe '#mark_as_spam' do
    subject(:mark_as_spam) { post :mark_as_spam }

    before do
      allow(controller).to receive(:spammable) { spammable }
      allow(controller).to receive(:spammable_path).and_return('/fake_spammable_path')

      expect_next(Spam::AkismetMarkAsSpamService, target: spammable)
        .to receive(:execute).and_return(execute_result)
    end

    context 'when user is admin', :enable_admin_mode do
      context 'when service returns truthy' do
        let(:execute_result) { true }

        it 'redirects with notice' do
          expect(mark_as_spam).to redirect_to('/fake_spammable_path')
          expect(mark_as_spam.request.flash[:notice]).to match(/Issue.*submitted.*successfully/)
        end
      end

      context 'when service returns falsey' do
        let(:execute_result) { false }

        it 'redirects with notice' do
          expect(mark_as_spam).to redirect_to('/fake_spammable_path')
          expect(mark_as_spam.request.flash[:alert]).to match(/Error/)
        end
      end
    end

    context 'when user is not admin' do
      let(:current_user) { build_stubbed(:user) }
      let(:execute_result) { true }

      it 'calls #access_denied!' do
        expect(controller).to receive(:access_denied!).and_return(false)

        mark_as_spam
      end
    end
  end

  describe '#spammable' do
    it 'raises when unimplemented' do
      expect { controller.send(:spammable) }.to raise_error(NotImplementedError)
    end
  end

  describe '#spammable_path' do
    it 'raises when unimplemented' do
      expect { controller.send(:spammable_path) }.to raise_error(NotImplementedError)
    end
  end
end
