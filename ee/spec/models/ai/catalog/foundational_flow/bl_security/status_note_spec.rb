# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::BlSecurity::StatusNote, feature_category: :duo_agent_platform do
  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:service_account) { create(:service_account, maintainer_of: project) }
  let_it_be_with_reload(:merge_request) do
    create(:merge_request, source_project: project, source_branch: 'feature', target_branch: 'master')
  end

  let(:workflow) do
    create(:duo_workflows_workflow, project: project, service_account: service_account,
      workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
      goal: merge_request.iid.to_s, status: 1)
  end

  let(:session_url) do
    "#{Gitlab::Routing.url_helpers.project_automate_agent_sessions_url(project)}/#{workflow.id}"
  end

  it 'does not note a session without a service account' do
    workflow.update!(service_account: nil, user: create(:user, developer_of: project))

    expect do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
    end.not_to change { merge_request.notes.count }
  end

  it 'does not note a merge request for an account that cannot post internal notes' do
    allow(Ability).to receive(:allowed?).and_call_original
    allow(Ability).to receive(:allowed?).with(service_account, :mark_note_as_internal, merge_request)
      .and_return(false)

    expect do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil,
        workflow: workflow)
    end.not_to change { merge_request.notes.count }
  end

  it 'does not note a merge request the session cannot comment on' do
    workflow.update!(user: create(:user, guest_of: project))
    allow(Ability).to receive(:allowed?).and_call_original
    allow(Ability).to receive(:allowed?).with(workflow.service_account, :create_note, merge_request)
      .and_return(false)

    expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }
      .not_to change { merge_request.notes.count }
  end

  describe 'the bl_security_status_note flag' do
    before do
      stub_feature_flags(bl_security_status_note: false)
    end

    it 'writes nothing from a session hook' do
      expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }
        .not_to change { merge_request.notes.count }
    end
  end

  describe 'the run hook' do
    it 'raises when the note cannot be created, so the failure is not lost' do
      unsaved = build(:note, noteable: merge_request, project: project, author: service_account)
      unsaved.errors.add(:note, :invalid)
      allow_next_instance_of(::Notes::CreateService) do |service|
        allow(service).to receive(:execute).and_return(unsaved)
      end

      expect do
        described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      end.to raise_error(described_class::NoteNotSavedError)
      expect(merge_request.notes.count).to eq(0)
    end

    it 'creates one internal note for the merge request with the session link' do
      expect do
        described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      end
        .to change { merge_request.notes.count }.by(1)

      note = merge_request.notes.last
      expect(note).to have_attributes(author: service_account, internal: true)
      expect(note.note).to eq(
        "<!-- bl_security_scan_status:#{workflow.id} -->\n" \
          "Business logic security scan is running. [session](#{session_url})"
      )
    end

    it 'links the workload job once the session has one' do
      workload = create(:duo_workflows_workload, workflow: workflow)
      job = create(:ci_build, pipeline: workload.workload.pipeline)
      job_url = Gitlab::Routing.url_helpers.project_job_url(project, job)

      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)

      expect(merge_request.notes.last.note).to include("[job](#{job_url})")
    end

    it 'ignores a public marker note by the same account' do
      create(:note, noteable: merge_request, project: project, author: service_account, internal: false,
        note: "#{described_class::MARKER_PREFIX}999999#{described_class::MARKER_SUFFIX}\nplanted")

      expect do
        described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      end.to change { merge_request.notes.where(internal: true).count }.by(1)
    end

    it 'ignores an internal marker that names no scan session on this merge request' do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      status_note = merge_request.notes.last
      planted = create(:note, noteable: merge_request, project: project, author: service_account, internal: true,
        note: "#{described_class::MARKER_PREFIX}#{non_existing_record_id}#{described_class::MARKER_SUFFIX}\nplanted")

      workflow.update!(status: 3)
      described_class::ON_SESSION_ENDED.call(workflow: workflow)

      expect(status_note.reload.note).to include('Business logic security scan finished.')
      expect(planted.reload.note).to end_with('planted')
    end

    it 'ignores an internal marker that names a scan session on another merge request' do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      status_note = merge_request.notes.last
      other_merge_request = create(:merge_request, source_project: project, source_branch: 'other')
      other = create(:duo_workflows_workflow, project: project, service_account: service_account,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: other_merge_request.iid.to_s, status: 1)
      create(:note, noteable: merge_request, project: project, author: service_account, internal: true,
        note: "#{described_class::MARKER_PREFIX}#{other.id}#{described_class::MARKER_SUFFIX}\nplanted")

      expect(described_class.find_note(merge_request, service_account)).to eq(status_note)
    end

    it 'keeps the first note of a session over a copy posted later' do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      status_note = merge_request.notes.last
      create(:note, noteable: merge_request, project: project, author: service_account, internal: true,
        note: "#{described_class::MARKER_PREFIX}#{workflow.id}#{described_class::MARKER_SUFFIX}\nplanted")

      expect(described_class.find_note(merge_request, service_account)).to eq(status_note)
    end

    it 'keeps one note for a session started on the head pipeline URL' do
      pipeline = create(:ci_pipeline, project: project, ref: merge_request.source_branch, source: :push)
      merge_request.update!(head_pipeline: pipeline)
      workflow.update!(goal: Gitlab::UrlBuilder.build(pipeline))

      described_class::ON_SESSION_ENDED.call(workflow: workflow)
      workflow.update!(status: 3)

      expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }
        .not_to change { merge_request.notes.count }
      expect(merge_request.notes.last.note).to include('Business logic security scan finished.')
    end

    it 'lets a triggered session take over a note a pipeline URL session left behind' do
      pipeline = create(:ci_pipeline, project: project, ref: merge_request.source_branch, source: :push)
      merge_request.update!(head_pipeline: pipeline)
      workflow.update!(goal: Gitlab::UrlBuilder.build(pipeline))
      described_class::ON_SESSION_ENDED.call(workflow: workflow)

      triggered = create(:duo_workflows_workflow, project: project, service_account: service_account,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: merge_request.iid.to_s, status: 1)

      expect { described_class::ON_SESSION_ENDED.call(workflow: triggered) }
        .not_to change { merge_request.notes.count }
      expect(merge_request.notes.last.note).to start_with("<!-- bl_security_scan_status:#{triggered.id} -->")
    end

    it 'finds the note a pipeline URL session owns over a triggered session note' do
      pipeline = create(:ci_pipeline, project: project, ref: merge_request.source_branch, source: :push)
      merge_request.update!(head_pipeline: pipeline)
      described_class::ON_SESSION_ENDED.call(workflow: workflow)

      manual = create(:duo_workflows_workflow, project: project, service_account: service_account,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: Gitlab::UrlBuilder.build(pipeline), status: 1)
      described_class::ON_SESSION_ENDED.call(workflow: manual)

      expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }
        .not_to change { merge_request.notes.count }
    end

    it 'leaves a later unrelated note by the same account alone' do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      status_note = described_class.find_note(merge_request, service_account)
      other = create(:note, project: project, noteable: merge_request, author: service_account, note: 'Finding thread')

      workflow.update!(status: 3)
      described_class::ON_SESSION_ENDED.call(workflow: workflow)

      expect(other.reload.note).to eq('Finding thread')
      expect(status_note.reload.note).to include('scan finished')
    end

    it 'updates the same note when the run reports again' do
      described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)

      expect do
        described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: workflow)
      end
        .not_to change { merge_request.notes.count }
    end

    it 'does nothing without a session' do
      expect { described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil, workflow: nil) }
        .not_to change { merge_request.notes.count }
    end
  end

  describe 'the session hooks' do
    { finished: [3, 'finished'], failed: [4, 'failed'], stopped: [5, 'was stopped'] }.each do |state, (code, wording)|
      it "says the scan #{wording} once the session is #{state}" do
        described_class::ON_SESSION_ENDED.call(workflow: workflow)

        workflow.update!(status: code)
        described_class::ON_SESSION_ENDED.call(workflow: workflow)

        expect(merge_request.notes.last.note).to include("Business logic security scan #{wording}")
        expect(merge_request.notes.count).to eq(1)
      end
    end

    it 'renders the session status, not the hook that fired last' do
      workflow.update!(status: 3)

      described_class::ON_SESSION_ENDED.call(workflow: workflow)

      expect(merge_request.notes.last.note).to include('Business logic security scan finished.')
    end

    it 'lets a newer session take over the note' do
      described_class::ON_SESSION_ENDED.call(workflow: workflow)
      newer = create(:duo_workflows_workflow, project: project, service_account: service_account,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: merge_request.iid.to_s, status: 1)

      described_class::ON_SESSION_ENDED.call(workflow: newer)

      expect(merge_request.notes.count).to eq(1)
      expect(merge_request.notes.last.note).to start_with("<!-- bl_security_scan_status:#{newer.id} -->")
    end

    it 'leaves the note of a newer session alone' do
      workflow
      newer = create(:duo_workflows_workflow, project: project, service_account: service_account,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: merge_request.iid.to_s, status: 0)
      described_class::ON_SESSION_ENDED.call(workflow: newer)
      note = described_class.find_note(merge_request, service_account)

      described_class::ON_SESSION_ENDED.call(workflow: workflow)

      expect(note.reload.note).to start_with("<!-- bl_security_scan_status:#{newer.id} -->")
      expect(merge_request.notes.count).to eq(1)
    end

    context 'when the merge request closes mid-scan' do
      let(:merge_request) do
        create(:merge_request, source_project: project, source_branch: 'closed-mid-scan', target_branch: 'master')
      end

      it 'updates the note to the final state' do
        described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil,
          workflow: workflow)
        merge_request.close!
        workflow.update!(status: 3)

        expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }.not_to change { Note.count }
        expect(merge_request.notes.last.note).to include('Business logic security scan finished.')
      end

      it 'updates the note when the merge request is merged instead of closed' do
        described_class::ON_RUN_FINISHED.call(project: project, resource: nil, response: nil,
          workflow: workflow)
        merge_request.update!(state_id: ::MergeRequest.available_states[:merged])
        workflow.update!(status: 3)

        expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }.not_to change { Note.count }
        expect(merge_request.notes.last.note).to include('Business logic security scan finished.')
      end

      it 'creates no note when it closed before the scan noted anything' do
        merge_request.close!

        expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }.not_to change { Note.count }
      end
    end

    it 'logs a note that cannot be locked, so the worker retries it' do
      allow(described_class).to receive(:in_lock)
        .and_raise(::Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)

      expect(::Gitlab::ErrorTracking).to receive(:track_and_raise_exception).with(
        instance_of(::Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError),
        hash_including(workflow_id: workflow.id)
      ).and_call_original
      expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }
        .to raise_error(::Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)
    end

    it 'updates the note when the session ends with no linked identity', :request_store do
      composite = create(:composite_identity_service_account_for_project, project: project)
      linked = create(:duo_workflows_workflow, project: project, service_account: composite,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: merge_request.iid.to_s, status: 1, user: create(:user, developer_of: project))

      linked.update!(status: 3)
      described_class::ON_SESSION_ENDED.call(workflow: linked)

      expect(merge_request.notes.last.note).to include('finished.')
    end

    it 'logs and stops when the account is linked to another user', :request_store do
      composite = create(:composite_identity_service_account_for_project, project: project)
      other = create(:user, developer_of: project)
      linked = create(:duo_workflows_workflow, project: project, service_account: composite,
        workflow_definition: ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::REFERENCE,
        goal: merge_request.iid.to_s, status: 3, user: create(:user, developer_of: project))
      ::Gitlab::Auth::Identity.link_from_scoped_user(composite, other)

      expect(::Gitlab::ErrorTracking).to receive(:track_exception).with(
        instance_of(::Gitlab::Auth::Identity::IdentityLinkMismatchError),
        hash_including(workflow_id: linked.id)
      )
      expect { described_class::ON_SESSION_ENDED.call(workflow: linked) }.not_to raise_error
      expect(merge_request.notes.count).to eq(0)
    end

    it 'does nothing when the goal names no merge request' do
      workflow.update!(goal: non_existing_record_iid.to_s)

      expect { described_class::ON_SESSION_ENDED.call(workflow: workflow) }
        .not_to change { merge_request.notes.count }
    end
  end
end
