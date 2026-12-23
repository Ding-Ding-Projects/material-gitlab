# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::JobArtifacts::LooseForeignKeyCleanerService, feature_category: :job_artifacts do
  let_it_be(:project) { create(:project) }
  let_it_be(:build) { create(:ci_build, project: project) }

  let(:schema) { Ci::ApplicationRecord.connection.current_schema }

  let(:loose_fk_definition) do
    ActiveRecord::ConnectionAdapters::ForeignKeyDefinition.new(
      'p_ci_job_artifacts',
      'projects',
      {
        column: 'project_id',
        on_delete: :async_delete,
        gitlab_schema: :gitlab_ci
      }
    )
  end

  let(:deleted_records) do
    [
      LooseForeignKeys::DeletedRecord.new(
        fully_qualified_table_name: "#{schema}.projects",
        primary_key_value: project.id
      )
    ]
  end

  let!(:artifact1) { create(:ci_job_artifact, :archive, job: build) }
  let!(:artifact2) { create(:ci_job_artifact, :metadata, job: build) }

  subject(:cleaner_service) do
    described_class.new(
      loose_foreign_key_definition: loose_fk_definition,
      connection: Ci::ApplicationRecord.connection,
      deleted_parent_records: deleted_records)
  end

  describe '#execute' do
    it 'captures the files in ci_deleted_objects before removing the artifact rows' do
      expect { cleaner_service.execute }
        .to change { Ci::JobArtifact.id_in([artifact1.id, artifact2.id]).count }.from(2).to(0)
        .and change { Ci::DeletedObject.count }.by(2)
    end

    it 'returns the number of affected rows and the table name' do
      expect(cleaner_service.execute).to eq(affected_rows: 2, table: 'p_ci_job_artifacts')
    end

    it 'reports the deletion as an async delete to the modification tracker' do
      expect(cleaner_service.async_delete?).to be(true)
    end

    it 'selects the artifacts with a LATERAL query per deleted project' do
      expected_query = <<~SQL.squish
        SELECT "lateral_rows".* FROM (VALUES (#{project.id})) AS parent("project_id"),
        LATERAL (SELECT "p_ci_job_artifacts".* FROM "p_ci_job_artifacts"
        WHERE "p_ci_job_artifacts"."project_id" = "parent"."project_id" LIMIT 500) lateral_rows LIMIT 500
      SQL

      recorder = ActiveRecord::QueryRecorder.new { cleaner_service.execute }

      expect(recorder.log).to include(a_string_including(expected_query))
    end

    it 'does not remove artifacts belonging to other projects' do
      other_artifact = create(:ci_job_artifact, :archive)

      cleaner_service.execute

      expect(Ci::JobArtifact.exists?(other_artifact.id)).to be(true)
    end

    context 'when a delete_limit is configured' do
      before do
        loose_fk_definition.options[:delete_limit] = 1
      end

      it 'only processes up to the limit per call' do
        expect { cleaner_service.execute }.to change { Ci::DeletedObject.count }.by(1)
      end
    end

    context 'with several deleted projects' do
      let_it_be(:other_project) { create(:project) }
      let_it_be(:other_build) { create(:ci_build, project: other_project) }

      let!(:other_artifact1) { create(:ci_job_artifact, :archive, job: other_build) }
      let!(:other_artifact2) { create(:ci_job_artifact, :metadata, job: other_build) }

      let(:deleted_records) do
        [project, other_project].map do |deleted_project|
          LooseForeignKeys::DeletedRecord.new(
            fully_qualified_table_name: "#{schema}.projects",
            primary_key_value: deleted_project.id
          )
        end
      end

      let(:artifact_ids) { [artifact1.id, artifact2.id, other_artifact1.id, other_artifact2.id] }

      it 'removes the artifacts of all of them' do
        expect { cleaner_service.execute }
          .to change { Ci::JobArtifact.id_in(artifact_ids).count }.from(4).to(0)
          .and change { Ci::DeletedObject.count }.by(4)
      end

      context 'when a delete_limit is configured' do
        before do
          loose_fk_definition.options[:delete_limit] = 3
        end

        it 'applies the limit to the batch as a whole', :aggregate_failures do
          expect(cleaner_service.execute).to eq(affected_rows: 3, table: 'p_ci_job_artifacts')
          expect(Ci::JobArtifact.id_in(artifact_ids).count).to eq(1)
        end
      end
    end

    context 'without deleted records' do
      let(:deleted_records) { [] }

      it 'does not query the artifacts', :aggregate_failures do
        result = nil
        recorder = ActiveRecord::QueryRecorder.new { result = cleaner_service.execute }

        expect(recorder.log).not_to include(a_string_including('p_ci_job_artifacts'))
        expect(result).to eq(affected_rows: 0, table: 'p_ci_job_artifacts')
      end
    end

    context 'when there are no matching artifacts' do
      let(:deleted_records) do
        [
          LooseForeignKeys::DeletedRecord.new(
            fully_qualified_table_name: "#{schema}.projects",
            primary_key_value: non_existing_record_id
          )
        ]
      end

      it 'does nothing and reports zero affected rows', :aggregate_failures do
        expect { cleaner_service.execute }.not_to change { Ci::DeletedObject.count }
        expect(cleaner_service.execute).to eq(affected_rows: 0, table: 'p_ci_job_artifacts')
      end
    end

    context 'with skip locked' do
      subject(:cleaner_service) do
        described_class.new(
          loose_foreign_key_definition: loose_fk_definition,
          connection: Ci::ApplicationRecord.connection,
          deleted_parent_records: deleted_records,
          with_skip_locked: true)
      end

      it 'still captures and removes the artifacts' do
        expect { cleaner_service.execute }
          .to change { Ci::JobArtifact.id_in([artifact1.id, artifact2.id]).count }.from(2).to(0)
          .and change { Ci::DeletedObject.count }.by(2)
      end

      it 'locks the rows inside the LATERAL subquery' do
        recorder = ActiveRecord::QueryRecorder.new { cleaner_service.execute }

        expect(recorder.log).to include(a_string_including('LIMIT 500 FOR UPDATE SKIP LOCKED) lateral_rows LIMIT 500'))
      end
    end
  end
end
