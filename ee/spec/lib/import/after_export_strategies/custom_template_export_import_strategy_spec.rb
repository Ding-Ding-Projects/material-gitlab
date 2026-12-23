# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Import::AfterExportStrategies::CustomTemplateExportImportStrategy, feature_category: :importers do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }

  let(:project) { create(:project, :import_scheduled, creator: user, import_type: 'gitlab_custom_project_template') }

  subject(:strategy) { described_class.new(export_into_project_id: project.id) }

  def failure_message(reason)
    format(_('Failed to create project from template: %{reason}'), reason: reason)
  end

  def save_export_into_target_like_saver
    target = strategy.export_upload_target(user)
    return unless target

    target.export_file = fixture_file_upload('spec/fixtures/project_export.tar.gz')
    target.save!
  end

  describe 'validations' do
    it 'export_into_project_id must be present' do
      expect(described_class.new(export_into_project_id: nil)).to be_invalid
      expect(described_class.new(export_into_project_id: 1)).to be_valid
    end
  end

  describe '#export_upload_target' do
    it 'returns an unsaved upload for the destination project and the user', :aggregate_failures do
      target = strategy.export_upload_target(user)

      expect(target).to be_new_record
      expect(target.project_id).to eq(project.id)
      expect(target.user).to eq(user)
    end

    it 'reads the flag once per job' do
      allow(Feature).to receive(:enabled?).and_call_original

      first_target = strategy.export_upload_target(user)

      expect(strategy.export_upload_target(user)).to be(first_target)
      expect(Feature).to have_received(:enabled?).with(:isolate_template_export_upload, user).once
    end

    it 'keeps answering without an upload when the flag is enabled later' do
      stub_feature_flags(isolate_template_export_upload: false)
      strategy.export_upload_target(user)

      stub_feature_flags(isolate_template_export_upload: true)

      expect(strategy.export_upload_target(user)).to be_nil
    end

    it 'keeps answering with the same upload when the flag is disabled later' do
      first_target = strategy.export_upload_target(user)

      stub_feature_flags(isolate_template_export_upload: false)

      expect(strategy.export_upload_target(user)).to be(first_target)
    end

    it 'uses the user as the flag actor', :aggregate_failures do
      other_user = create(:user)
      other_strategy = described_class.new(export_into_project_id: project.id)
      stub_feature_flags(isolate_template_export_upload: user)

      expect(strategy.export_upload_target(user)).to be_present
      expect(other_strategy.export_upload_target(other_user)).to be_nil
    end

    context 'when isolate_template_export_upload is disabled' do
      before do
        stub_feature_flags(isolate_template_export_upload: false)
      end

      it 'returns no upload' do
        expect(strategy.export_upload_target(user)).to be_nil
      end
    end
  end

  describe '#execute' do
    before do
      allow_next_instance_of(ProjectExportWorker) do |job|
        allow(job).to receive(:jid).and_return(SecureRandom.hex(8))
      end

      stub_licensed_features(custom_project_templates: true)
      allow(RepositoryImportWorker).to receive(:new).and_return(repository_import_worker)
      allow(repository_import_worker).to receive(:perform)
    end

    let(:repository_import_worker) { RepositoryImportWorker.new }

    shared_examples 'a template export failure' do
      shared_examples 'a failed template import' do
        it 'fails the destination project with a readable error', :aggregate_failures do
          strategy.execute(user, project_template)

          expect(project.reload.import_state).to be_failed
          expect(project.import_state.last_error)
            .to eq(failure_message(_('The template export file is missing')))
        end

        it 'records the specific error and does not import the repository', :aggregate_failures do
          expect(repository_import_worker).not_to receive(:perform)

          expect(strategy.execute(user, project_template)).to be(false)

          expect(project_template.import_export_shared.errors)
            .to contain_exactly(_('The template export file is missing'))
        end
      end

      context 'when there is no export file' do
        before do
          allow(strategy).to receive(:export_file).and_return(nil)
        end

        it_behaves_like 'a failed template import'
      end

      context 'when the export file does not exist in storage' do
        before do
          allow(strategy).to receive(:export_file)
            .and_return(instance_double(CarrierWave::SanitizedFile, exists?: false))
        end

        it_behaves_like 'a failed template import'
      end

      context 'when checking the export file in object storage raises' do
        let(:excon_error) { Excon::Error::Socket.new(StandardError.new('https://storage.example.com/secret-bucket')) }

        before do
          allow(strategy).to receive(:export_file).and_return(instance_double(CarrierWave::Storage::Fog::File))
          allow(strategy.send(:export_file)).to receive(:exists?).and_raise(excon_error)
        end

        it 'fails the destination project without leaking the storage error', :aggregate_failures do
          allow(::Gitlab::ErrorTracking).to receive(:track_exception).and_call_original

          strategy.execute(user, project_template)

          expect(::Gitlab::ErrorTracking).to have_received(:track_exception).with(excon_error, project_id: project.id)
          expect(project.reload.import_state).to be_failed
          expect(project.import_state.last_error)
            .to eq(failure_message(_('The template export file is missing')))
        end
      end
    end

    context 'when the export job saved into its own upload' do
      let_it_be_with_refind(:project_template) { create(:project, :small_repo, creator: user) }

      before do
        save_export_into_target_like_saver
      end

      it 'moves the archive to the import file of the same upload', :aggregate_failures do
        target = strategy.export_upload_target(user)

        strategy.execute(user, project_template)

        expect(ImportExportUpload.where(project: project).pluck(:id)).to eq([target.id])
        expect(target.reload.import_file.file).to be_present.and(satisfy(&:exists?))
        expect(target[:export_file]).to be_nil
      end

      it 'removes the export from the upload before the import starts' do
        target = strategy.export_upload_target(user)
        export_file_when_import_starts = nil
        allow(repository_import_worker).to receive(:perform) do
          export_file_when_import_starts = ImportExportUpload.find(target.id)[:export_file]
        end

        strategy.execute(user, project_template)

        expect(export_file_when_import_starts).to be_nil
      end

      it 'does not touch the template uploads', :aggregate_failures do
        template_upload = create(:import_export_upload, project: project_template, user: user)
        expect(project_template).not_to receive(:remove_export_for_user)

        expect { strategy.execute(user, project_template) }.not_to change {
          [ImportExportUpload.where(project: project_template).count, template_upload.reload.attributes]
        }

        expect(template_upload[:export_file]).to be_present
      end

      it 'does not wait for an export of the template', :aggregate_failures do
        expect(strategy).not_to receive(:sleep)
        expect(project_template).not_to receive(:export_file_exists?)

        expect(strategy.execute(user, project_template)).to be(true)
        expect(strategy.export_upload_target(user).reload.import_file.file).to be_present
      end

      it 'removes the export from its own upload when the archive cannot be read from storage', :aggregate_failures do
        target = strategy.export_upload_target(user)
        template_upload = create(:import_export_upload, project: project_template, user: user)
        allow(target).to receive(:import_file=)
          .and_raise(Excon::Error::Socket.new(StandardError.new('bucket.storage.example.com')))

        strategy.execute(user, project_template)

        expect(target.reload[:export_file]).to be_nil
        expect(template_upload.reload[:export_file]).to be_present
        expect(project.reload.import_state.last_error)
          .to eq(failure_message(_('The template export could not be read from storage')))
      end

      it 'keeps the archive in the import file when the import fails', :aggregate_failures do
        allow(repository_import_worker).to receive(:perform).and_raise(StandardError, 'import failed')

        expect(strategy.execute(user, project_template)).to be(false)

        target = strategy.export_upload_target(user).reload
        expect(target[:export_file]).to be_nil
        expect(target.import_file.file).to be_present
      end

      context 'when the flag is disabled after the job saved its upload' do
        before do
          stub_feature_flags(isolate_template_export_upload: false)
        end

        it 'keeps the path chosen by the job', :aggregate_failures do
          template_upload = create(:import_export_upload, project: project_template, user: user)
          target = strategy.export_upload_target(user)
          expect(project_template).not_to receive(:remove_export_for_user)

          expect { strategy.execute(user, project_template) }
            .not_to change { template_upload.reload.attributes }

          expect(target.reload.import_file.file).to be_present
          expect(target[:export_file]).to be_nil
        end
      end

      it_behaves_like 'a template export failure'
    end

    context 'when the export service saves the archive' do
      let_it_be_with_refind(:project_template) { create(:project, :small_repo, maintainers: user) }

      it 'imports the repository of the template' do
        expect(repository_import_worker).to receive(:perform).with(project.id).and_call_original

        Projects::ImportExport::ExportService.new(project_template, user).execute(strategy)

        expect(project_template.repository.ls_files('HEAD')).to eq project.repository.ls_files('HEAD')
      end
    end

    context 'when the export job did not ask for an upload' do
      let!(:project_template) { create(:project, :small_repo, :with_export, creator: user) }

      it 'uses the shared upload of the template' do
        expect(project_template).to receive(:remove_export_for_user).with(user)

        strategy.execute(user, project_template)
      end
    end

    context 'when isolate_template_export_upload is disabled' do
      let!(:project_template) { create(:project, :small_repo, :with_export, creator: user) }

      before do
        stub_feature_flags(isolate_template_export_upload: false)
        save_export_into_target_like_saver
      end

      it 'updates the project import_source with the path to import' do
        strategy.execute(user, project_template)

        expect(project.reload.import_export_upload_by_user(user).import_file.file).not_to be_nil
      end

      it 'imports repository' do
        expect(repository_import_worker).to receive(:perform).with(project.id).and_call_original

        strategy.execute(user, project_template)

        expect(project_template.repository.ls_files('HEAD')).to eq project.repository.ls_files('HEAD')
      end

      it 'removes the exported project file after the import' do
        expect(project_template).to receive(:remove_export_for_user).with(user)

        strategy.execute(user, project_template)
      end

      describe 'export_file' do
        before do
          allow(strategy).to receive(:project).and_return(project_template)
        end

        it 'returns the path from object storage' do
          strategy.execute(user, project_template)

          expect(strategy.send(:export_file)).not_to be_nil
        end

        it 'returns nil when the user has no export of the template' do
          allow(strategy).to receive(:current_user).and_return(create(:user))

          expect(strategy.send(:export_file)).to be_nil
        end
      end

      context 'when we fail to transfer the upload to the new project' do
        before do
          dummy_upload = ImportExportUpload.new.tap do |upload|
            allow(upload).to receive(:save!) do
              upload.errors.add(:base, 'something wrong with file')
              raise ActiveRecord::RecordInvalid, upload
            end
          end
          allow(ImportExportUpload).to receive(:new).and_return(dummy_upload)
        end

        it 'logs the error to the shared object' do
          strategy.execute(user, project_template)

          expect(project_template.import_export_shared.errors)
            .to include('Validation failed: something wrong with file')

          expect(project.reload.import_state.status).to eq('failed')
          expect(project.import_state.last_error).to eq('something wrong with file')
        end
      end

      it_behaves_like 'a template export failure'

      context 'when reading the template export from object storage raises' do
        it 'fails the destination project without leaking the storage error' do
          allow(strategy).to receive(:prepare_template_environment)
            .and_raise(Excon::Error::Socket.new(StandardError.new('bucket.storage.example.com')))

          strategy.execute(user, project_template)

          expect(project.reload.import_state.last_error)
            .to eq(failure_message(_('The template export could not be read from storage')))
        end
      end

      context 'when the strategy fails with an error that is not safe to show' do
        let(:generic_error) { failure_message(_('An unexpected error occurred')) }

        where(:error_class, :message) do
          StandardError                  | 'PG::UndefinedTable bucket.s3.internal host=db01'
          ActiveRecord::StatementInvalid | 'PG::UndefinedTable: ERROR: relation "secrets" does not exist'
          Fog::Errors::Error             | 'bucket.s3.internal host=db01'
          SocketError                    | 'getaddrinfo: Name or service not known (db01.internal)'
        end

        with_them do
          it 'reports an unexpected error and leaves the details to error tracking', :aggregate_failures do
            error = error_class.new(message)
            allow(strategy).to receive(:prepare_template_environment).and_raise(error)
            allow(::Gitlab::ErrorTracking).to receive(:track_exception).and_call_original

            expect(strategy.execute(user, project_template)).to be(false)

            expect(::Gitlab::ErrorTracking).to have_received(:track_exception).with(error, anything)
            expect(project.reload.import_state).to be_failed
            expect(project.import_state.last_error).to eq(generic_error)
            expect(project.import_state.last_error).not_to include(message)
          end
        end

        it 'reports an unexpected error for an object storage client error', :aggregate_failures do
          error = Aws::S3::Errors::AccessDenied.new(nil, 'bucket.s3.internal')
          allow(strategy).to receive(:prepare_template_environment).and_raise(error)

          strategy.execute(user, project_template)

          expect(project.reload.import_state.last_error).to eq(generic_error)
          expect(project.import_state.last_error).not_to include('bucket.s3.internal')
        end
      end

      context 'when the export is not ready' do
        before do
          allow(strategy).to receive(:sleep)
          allow(project_template).to receive(:export_file_exists?).and_return(false)
        end

        it 'fails the destination project and re-raises the error' do
          expect { strategy.execute(user, project_template) }
            .to raise_error(described_class::ExportNotReadyError)

          aggregate_failures do
            expect(project.reload.import_state).to be_failed
            expect(project.import_state.last_error)
              .to eq(failure_message(_('The template export was not ready in time')))
          end
        end
      end

      context 'when the destination project cannot be failed anymore' do
        before do
          allow(strategy).to receive(:export_file).and_return(nil)
        end

        it 'does not change an import that already finished' do
          project.import_state.update!(status: 'finished')

          expect { strategy.execute(user, project_template) }.not_to change { project.import_state.reload.attributes }
        end

        it 'does not overwrite the error of an import that already failed' do
          project.import_state.update!(status: 'failed', last_error: 'original error')

          expect { strategy.execute(user, project_template) }.not_to change { project.import_state.reload.attributes }
        end

        it 'does not overwrite an error recorded by a better source', :aggregate_failures do
          project.import_state.update!(last_error: 'original error')

          strategy.execute(user, project_template)

          expect(project.import_state.reload.last_error).to eq('original error')
          expect(project.import_state).to be_scheduled
        end

        it 'does not mask the original error when failing the destination raises', :aggregate_failures do
          allow(::Project).to receive(:find_by_id).and_raise(ActiveRecord::ConnectionNotEstablished)
          allow(::Gitlab::ErrorTracking).to receive(:track_exception).and_call_original

          expect(strategy.execute(user, project_template)).to be(false)
          expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
            .with(an_instance_of(ActiveRecord::ConnectionNotEstablished), project_id: project.id)
          expect(project_template.import_export_shared.errors)
            .to contain_exactly(_('The template export file is missing'))
        end
      end
    end
  end

  describe 'concurrent exports of the same template by the same user' do
    let_it_be(:template) { create(:project, :small_repo, maintainers: user) }

    let_it_be_with_reload(:destination_a) do
      create(:project, :import_scheduled, creator: user, import_type: 'gitlab_custom_project_template')
    end

    let_it_be_with_reload(:destination_b) do
      create(:project, :import_scheduled, creator: user, import_type: 'gitlab_custom_project_template')
    end

    let(:strategy_a) { described_class.new(export_into_project_id: destination_a.id) }
    let(:strategy_b) { described_class.new(export_into_project_id: destination_b.id) }
    let(:import_worker) { RepositoryImportWorker.new }

    before do
      stub_licensed_features(custom_project_templates: true)
      allow(RepositoryImportWorker).to receive(:new).and_return(import_worker)
      allow(import_worker).to receive(:perform)

      # The second job runs on another pod, where the lock file of the first one does not exist.
      allow(strategy_b).to receive(:locks_present?).and_return(false)
      # The second export runs completely between the save and the read of the first one.
      allow(strategy_a).to receive(:strategy_execute).and_wrap_original do |original|
        export(strategy_b)
        original.call
      end
    end

    def export(strategy)
      Projects::ImportExport::ExportService.new(Project.find(template.id), user).execute(strategy)
    end

    shared_examples 'isolated template exports' do
      it 'imports each export into its own destination project', :aggregate_failures do
        export(strategy_a)

        [destination_a, destination_b].each do |destination|
          uploads = ImportExportUpload.where(project: destination).to_a

          expect(uploads.size).to eq(1)
          expect(uploads.first.import_file.file).to be_present.and(satisfy(&:exists?))
          expect(uploads.first[:export_file]).to be_nil
          expect(destination.import_state.reload).not_to be_failed
          expect(import_worker).to have_received(:perform).with(destination.id)
        end
      end

      it 'leaves the template export of the user untouched', :aggregate_failures do
        template_upload = create(:import_export_upload, project: template, user: user)

        expect { export(strategy_a) }.not_to change { template_upload.reload.attributes }

        expect(template_upload[:export_file]).to be_present
      end
    end

    context 'with local storage' do
      it_behaves_like 'isolated template exports'
    end

    context 'with object storage' do
      before do
        stub_uploads_object_storage(ImportExportUploader)
      end

      it_behaves_like 'isolated template exports'
    end

    context 'when isolate_template_export_upload is disabled' do
      before do
        stub_feature_flags(isolate_template_export_upload: false)
      end

      it 'loses the first export to the second job (the race this flag fixes)', :aggregate_failures do
        export(strategy_a)

        expect(destination_a.import_state.reload.last_error)
          .to eq(failure_message(_('The template export file is missing')))
        expect(ImportExportUpload.where(project: destination_b).to_a.first.import_file.file).to be_present
      end
    end
  end
end
