# frozen_string_literal: true

require 'spec_helper'

RSpec.describe BulkImports::FileTransfer::GroupConfig, feature_category: :importers do
  let_it_be(:exportable) { create(:group) }
  let_it_be(:hex) { '123' }

  let(:offline) { false }

  before do
    allow(SecureRandom).to receive(:hex).and_return(hex)
  end

  subject(:config) { described_class.new(exportable, offline: offline) }

  describe '#portable_tree' do
    it 'returns portable tree' do
      expect_next_instance_of(::Gitlab::ImportExport::AttributesFinder) do |finder|
        expect(finder).to receive(:find_root).with(:group).and_call_original
      end

      expect(config.portable_tree).not_to be_empty
    end
  end

  describe '#export_path' do
    it 'returns tmpdir location' do
      expect(config.export_path).to include(File.join(Dir.tmpdir, 'bulk_imports'))
    end
  end

  describe '#portable_relations' do
    it 'returns a list of top level exportable relations' do
      expect(config.portable_relations).to include('milestones', 'badges', 'boards', 'labels')
    end

    it 'includes max_iids relation' do
      expect(config.portable_relations).to include('max_iids')
    end

    it 'excludes members for direct transfer' do
      expect(config.portable_relations).not_to include('members')
    end

    it 'excludes wiki for direct transfer' do
      expect(config.portable_relations).not_to include('wiki')
    end

    context 'when exporting for offline transfer' do
      let(:offline) { true }

      it 'includes members' do
        expect(config.portable_relations).to include('members')
      end

      it 'excludes wiki without a licensed group wikis feature' do
        expect(config.portable_relations).not_to include('wiki')
      end
    end
  end

  describe '#top_relation_tree' do
    it 'returns relation tree of a top level relation' do
      expect(config.top_relation_tree('boards')).to include(
        'lists' => a_hash_including({
          'board' => anything,
          'label' => anything
        })
      )
    end
  end

  describe '#relation_excluded_keys' do
    it 'returns excluded keys for relation' do
      expect(config.relation_excluded_keys('group')).to include('owner_id')
    end
  end

  describe '#relation_included_keys' do
    it 'returns included keys for relation' do
      expect(config.relation_included_keys('user')).to include('id', 'name')
    end
  end

  describe '#batchable_relation?' do
    context 'when relation is batchable' do
      it 'returns true' do
        expect(config.batchable_relation?('labels')).to be(true)
      end
    end

    context 'when relation is not batchable' do
      it 'returns false' do
        expect(config.batchable_relation?('namespace_settings')).to be(false)
      end
    end

    context 'when relation is not listed as portable' do
      it 'returns false' do
        expect(config.batchable_relation?('foo')).to be(false)
      end
    end
  end

  describe '#batchable_relations' do
    it 'returns a list of collection associations for a group' do
      expect(config.batchable_relations).to include('labels', 'boards', 'milestones')
      expect(config.batchable_relations).not_to include('namespace_settings')
    end
  end

  describe '#export_service_for' do
    context 'when relation is a tree' do
      it 'returns TreeExportService' do
        expect(config.export_service_for('labels')).to eq(BulkImports::TreeExportService)
      end
    end

    context 'when relation is a file' do
      it 'returns FileExportService' do
        expect(config.export_service_for('uploads')).to eq(BulkImports::FileExportService)
      end
    end

    context 'when relation is max_iids' do
      it 'returns MaxIidsExportService' do
        expect(config.export_service_for('max_iids')).to eq(Import::BulkImports::MaxIidsExportService)
      end
    end

    context 'when relation is unknown' do
      it 'raises' do
        expect { config.export_service_for('foo') }.to raise_error(BulkImports::Error, 'Unsupported export relation')
      end
    end
  end

  describe '#commit_notes_export_via_git?' do
    it 'returns false for every group relation (commit_notes is project-only)', :aggregate_failures do
      config.portable_relations.each do |relation|
        expect(config.commit_notes_export_via_git?(relation)).to be(false)
      end
    end
  end

  describe '#relation_has_user_contributions?' do
    subject(:has_user_contributions) { described_class.new(exportable).relation_has_user_contributions?(relation) }

    let(:relation) { 'iterations' }

    context 'when the relation has user contribitions' do
      before do
        # No group imports have user contribitions
        allow_next_instance_of(::Gitlab::ImportExport::AttributesFinder) do |instance|
          allow(instance).to receive(:find_included_keys).with(relation).and_return(%w[author_id start_date])
        end
      end

      it { is_expected.to be(true) }
    end

    context 'when the relation does not have user contribitions' do
      it { is_expected.to be(false) }
    end
  end
end
