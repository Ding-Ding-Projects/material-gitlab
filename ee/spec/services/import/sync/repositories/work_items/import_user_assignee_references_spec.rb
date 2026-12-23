# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Import::Sync::Repositories::WorkItems::ImportUserAssigneeReferences, feature_category: :importers do
  let_it_be(:group) { create(:group) }
  let_it_be(:group_project) { create(:project, group: group) }
  let_it_be(:import_user) { create(:user, :import_user) }
  let_it_be(:namespace_import_user) { create(:namespace_import_user, namespace: group, import_user: import_user) }

  let(:project) { group_project }
  let(:repository) { create(:import_sync_repository, :oauth, project: project) }
  let(:issue) { create(:issue, project: project) }
  let(:importer) do
    instance_double(Gitlab::GithubImport::Importer::IssueImporter, push_assignee_placeholder_references: nil)
  end

  def references_for(before:, after:)
    described_class.new(repository, record: issue, importer: importer,
      assignee_ids_before: before, assignee_ids_after: after)
  end

  it 'saves the record in a transaction' do
    expect(issue.class).to receive(:transaction).and_call_original

    expect { |block| references_for(before: nil, after: nil).save_record(&block) }.to yield_control
  end

  shared_examples 'leaves the references alone' do
    it 'reads and pushes no references' do
      expect(Import::SourceUserPlaceholderReference).not_to receive(:for_placeholder_user_record)

      references = references_for(before: assignee_ids, after: assignee_ids)
      references.save_record { nil }

      expect(importer).not_to have_received(:push_assignee_placeholder_references)
      expect(references.handled_user_ids).to be_empty
    end
  end

  context 'when the root namespace is a personal namespace' do
    let(:project) { create(:project) }
    let(:assignee_ids) { [project.namespace.owner_id] }

    it_behaves_like 'leaves the references alone'
  end

  context 'when the root namespace has no import user' do
    let(:project) { create(:project, group: create(:group)) }
    let(:assignee_ids) { [import_user.id] }

    it_behaves_like 'leaves the references alone'
  end

  context 'when the record has no assignees' do
    let(:assignee_ids) { nil }

    it_behaves_like 'leaves the references alone'
  end

  context 'when the import user is assigned' do
    let(:source_user) { create(:import_source_user, namespace: group, placeholder_user: import_user) }
    let(:other_source_user) { create(:import_source_user, namespace: group, placeholder_user: import_user) }
    let(:references) { references_for(before: [import_user.id], after: [import_user.id]) }

    def create_reference(source_user)
      create(:import_source_user_placeholder_reference, source_user: source_user, model: 'IssueAssignee',
        user_reference_column: 'user_id', numeric_key: nil,
        composite_key: { 'user_id' => import_user.id, 'issue_id' => issue.id })
    end

    it 'keeps the reference of the right source user and deletes the others' do
      current = create_reference(source_user)
      create_reference(other_source_user)
      allow(importer).to receive(:assignee_source_user_id).with(import_user.id).and_return(source_user.id)

      references.save_record { nil }

      expect(Import::SourceUserPlaceholderReference.all).to contain_exactly(current)
      expect(importer).not_to have_received(:push_assignee_placeholder_references)
      expect(references.handled_user_ids).to eq([import_user.id])
    end

    it 'pushes the reference of the right source user when it is missing' do
      create_reference(other_source_user)
      allow(importer).to receive(:assignee_source_user_id).with(import_user.id).and_return(source_user.id)

      references.save_record { nil }

      expect(Import::SourceUserPlaceholderReference.count).to eq(0)
      expect(importer).to have_received(:push_assignee_placeholder_references).with(issue, user_ids: [import_user.id])
    end

    it 'removes every reference and pushes none when the GitHub assignee has no source user' do
      create_reference(source_user)
      allow(importer).to receive(:assignee_source_user_id).and_return(nil)

      references.save_record { nil }

      expect(Import::SourceUserPlaceholderReference.count).to eq(0)
      expect(importer).not_to have_received(:push_assignee_placeholder_references)
    end

    it 'keeps the references when the save fails' do
      create_reference(other_source_user)
      allow(importer).to receive(:assignee_source_user_id).and_return(source_user.id)

      expect { references.save_record { raise ActiveRecord::RecordInvalid } }.to raise_error(ActiveRecord::RecordInvalid)

      expect(Import::SourceUserPlaceholderReference.count).to eq(1)
      expect(importer).not_to have_received(:push_assignee_placeholder_references)
    end

    it 'raises before the transaction and keeps the references when the waiting references fail to load' do
      create_reference(other_source_user)
      allow(importer).to receive(:assignee_source_user_id).and_return(source_user.id)
      allow(Import::Sync::Repositories::ReconcileCursor).to receive(:load_placeholder_references!)
        .with(project, repository_id: repository.id)
        .and_raise(Import::Sync::Errors::PlaceholderReferenceLoadError)
      expect(issue.class).not_to receive(:transaction)
      saved = false

      expect { references.save_record { saved = true } }
        .to raise_error(Import::Sync::Errors::PlaceholderReferenceLoadError)

      expect(saved).to be(false)
      expect(Import::SourceUserPlaceholderReference.count).to eq(1)
      expect(importer).not_to have_received(:push_assignee_placeholder_references)
    end
  end
end
