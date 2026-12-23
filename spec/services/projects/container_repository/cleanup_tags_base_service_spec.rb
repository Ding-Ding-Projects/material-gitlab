# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::ContainerRepository::CleanupTagsBaseService, feature_category: :container_registry do
  let(:params) { {} }
  let(:service) do
    described_class.new(container_repository: instance_double(ContainerRepository), params: params)
  end

  let(:tag) { Struct.new(:name) }

  def selected_names(names)
    tags = names.map { |name| tag.new(name) }

    service.send(:filter_by_name!, tags)

    tags.map(&:name)
  end

  describe '#filter_by_name!' do
    context 'when the delete pattern has top-level alternatives' do
      let(:params) { { 'name_regex_delete' => '.*-dev|tmp' } }

      it 'selects only complete tag names' do
        names = %w[app-dev feature-dev-2 my-dev-build stable-tmp tmp v1.0.0]

        expect(selected_names(names)).to match_array(%w[app-dev tmp])
      end
    end

    context 'when the keep pattern has top-level alternatives' do
      let(:params) { { 'name_regex_delete' => '.*', 'name_regex_keep' => 'release|prod-.*' } }

      it 'does not narrow the existing keep behavior' do
        names = %w[release release-extra prod-a xprod-a stale]

        expect(selected_names(names)).to eq(['stale'])
      end
    end

    context 'when a tag matches both patterns' do
      let(:params) { { 'name_regex_delete' => '.*-dev|tmp', 'name_regex_keep' => 'app-dev|tmp' } }

      it 'preserves the tag' do
        expect(selected_names(%w[app-dev tmp stable])).to be_empty
      end
    end

    context 'when using the deprecated delete parameter' do
      let(:params) { { 'name_regex' => '.*-dev|tmp' } }

      it 'also selects only complete tag names' do
        expect(selected_names(%w[app-dev feature-dev-2 tmp stable-tmp])).to match_array(%w[app-dev tmp])
      end
    end

    context 'when an alternative precedes an unclosed quote' do
      let(:params) { { 'name_regex_delete' => 'x|\\Qy' } }

      it 'keeps the tag matching the first alternative' do
        expect(selected_names(%w[x y stable])).to be_empty
      end
    end

    context 'when the pattern ends in an open quote' do
      let(:params) { { 'name_regex_delete' => '\\Qapp-dev|tmp' } }

      it 'does not newly select tags for deletion' do
        expect(selected_names(%w[app-dev tmp app-dev|tmp])).to be_empty
      end
    end
  end
end
