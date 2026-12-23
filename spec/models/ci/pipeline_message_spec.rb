# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::PipelineMessage, feature_category: :continuous_integration do
  it 'belongs to a pipeline through composite keys, as the inverse of its messages' do
    is_expected.to belong_to(:pipeline).class_name('Ci::Pipeline')
      .with_query_constraints([:pipeline_id, :partition_id]).with_primary_key([:id, :partition_id])
      .inverse_of(:messages)
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:project_id) }
    it { is_expected.to validate_presence_of(:pipeline) }

    describe 'for content' do
      subject(:message) { described_class.new(pipeline: pipeline, content: content, project_id: pipeline.project_id) }

      let_it_be(:pipeline) { create(:ci_pipeline) }

      context 'when message content is longer than the limit' do
        let(:content) { 'x' * (described_class::MAX_CONTENT_LENGTH + 1) }

        it 'is truncated with ellipsis' do
          message.save!

          expect(message.content).to end_with('x...')
          expect(message.content.length).to eq(described_class::MAX_CONTENT_LENGTH)
        end
      end

      context 'when message is not present' do
        let(:content) { '' }

        it 'returns an error' do
          expect(message.save).to be_falsey
          expect(message.errors[:content]).to be_present
        end
      end

      context 'when message content is valid' do
        let(:content) { 'valid message content' }

        it 'is saved with default error severity' do
          message.save!

          expect(message.content).to eq(content)
          expect(message.severity).to eq('error')
          expect(message).to be_error
        end

        it 'is persist the defined severity' do
          message.severity = :warning

          message.save!

          expect(message.content).to eq(content)
          expect(message.severity).to eq('warning')
          expect(message).to be_warning
        end
      end
    end
  end
end
