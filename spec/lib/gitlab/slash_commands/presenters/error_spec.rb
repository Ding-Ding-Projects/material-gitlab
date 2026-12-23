# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::SlashCommands::Presenters::Error do
  subject(:message) { described_class.new('Error').message }

  it { is_expected.to be_a(Hash) }

  it 'shows the error message' do
    expect(message[:response_type]).to be(:ephemeral)
    expect(message[:status]).to eq(200)
    expect(message[:text]).to eq('Error')
  end
end
