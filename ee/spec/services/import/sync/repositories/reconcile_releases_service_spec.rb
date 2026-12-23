# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Import::Sync::Repositories::ReconcileReleasesService, feature_category: :importers do
  let(:repository) do
    create(
      :import_sync_repository,
      :oauth,
      authority_state: authority_state,
      application_generation: application_generation,
      provider_full_name: 'example/connected'
    )
  end

  let!(:releases_state) do
    create(
      :import_sync_repository_state,
      repository: repository,
      domain: :releases,
      desired_generation: 2,
      synced_generation: 1
    )
  end

  let(:authority_state) { :provider_canonical }
  let(:application_generation) { 3 }
  let(:current_time) { Time.zone.parse('2026-08-25 12:00:00') }
  let(:lease_context) do
    instance_double(
      Import::Sync::Repositories::ApplicationLease::Context,
      verify_repository!: true,
      verify!: true,
      renew!: true
    )
  end

  let(:release_response) { { id: 601, tag_name: 'v1.0', updated_at: Time.zone.parse('2026-08-25 11:55:00') } }
  let(:second_release) { release_response.merge(id: 602, tag_name: 'v2.0') }
  let(:page_two_url) { 'https://api.github.com/repositories/1/releases?page=2&per_page=100' }
  let(:client) { instance_double(Gitlab::GithubImport::Client) }
  let(:authentication) { instance_double(Import::Sync::Repositories::Authentication) }
  let(:release_reconciler) do
    instance_double(Import::Sync::Repositories::WorkItems::ReconcileReleaseService, execute: nil)
  end

  let(:release_remover) do
    instance_double(Import::Sync::Repositories::WorkItems::RemoveDeletedReleasesService, execute: nil)
  end

  let(:allow_cutover) { false }

  subject(:service) do
    described_class.new(
      repository,
      application_generation: application_generation,
      allow_cutover: allow_cutover,
      now: -> { current_time }
    )
  end

  before do
    allow(Import::Sync::Repositories::WorkItems::ReconcileReleaseService).to receive(:new)
      .and_return(release_reconciler)
    allow(Import::Sync::Repositories::WorkItems::RemoveDeletedReleasesService).to receive(:new)
      .and_return(release_remover)
    allow(client).to receive(:each_page)
      .with(:releases, nil, 'example/connected', {})
      .and_yield(Gitlab::GithubImport::Client::Page.new([release_response], nil))
    allow(authentication).to receive(:client).with(parallel: true).and_return(client)
    allow(Import::Sync::Repositories::Authentication).to receive(:for).with(repository).and_return(authentication)
  end

  def persisted_cursor
    Gitlab::Json::SafeParser.parse(releases_state.reload.cursor)
  end

  def stub_two_release_pages
    allow(client).to receive(:each_page)
      .with(:releases, nil, 'example/connected', {}) do |*_args, &block|
        block.call(Gitlab::GithubImport::Client::Page.new([release_response], nil, page_two_url))
        block.call(Gitlab::GithubImport::Client::Page.new([second_release], page_two_url, nil))
      end
    allow(client).to receive(:each_page)
      .with(:releases, page_two_url, 'example/connected', {})
      .and_yield(Gitlab::GithubImport::Client::Page.new([second_release], page_two_url, nil))
  end

  describe '#execute' do
    it 'removes releases deleted on GitHub, applies the listed ones and records the pass', :aggregate_failures do
      calls = []
      allow(release_remover).to receive(:execute) { calls << :remove }
      allow(release_reconciler).to receive(:execute) { calls << :apply }

      result = service.execute(lease_context: lease_context)

      expect(calls).to eq(%i[remove apply])
      expect(Import::Sync::Repositories::WorkItems::RemoveDeletedReleasesService).to have_received(:new)
        .with(repository, client: client, lease_context: lease_context)
      expect(Import::Sync::Repositories::WorkItems::ReconcileReleaseService).to have_received(:new)
        .with(repository, client: client, verify_fence: an_instance_of(Proc))
      expect(release_reconciler).to have_received(:execute).with(release_response)
      expect(result).to eq(applied_domains: %w[releases], follow_up: false)
      expect(releases_state.reload).to have_attributes(
        synced_generation: 2,
        state: 'current',
        cursor: nil,
        last_sync_started_at: current_time,
        last_successful_sync_at: current_time
      )
      expect(lease_context).to have_received(:verify_repository!).with(repository.id)
    end

    it 'gives the release reconciler a fence that verifies the lease' do
      service.execute(lease_context: lease_context)
      allow(lease_context).to receive(:verify!).and_raise(Import::Sync::Repositories::ApplicationLease::LostLeaseError)

      expect(Import::Sync::Repositories::WorkItems::ReconcileReleaseService)
        .to have_received(:new) do |*, verify_fence:, **|
          expect { verify_fence.call }.to raise_error(Import::Sync::Repositories::ApplicationLease::LostLeaseError)
        end
    end

    it 'renews the lease before every listed release' do
      calls = []
      allow(client).to receive(:each_page)
        .with(:releases, nil, 'example/connected', {})
        .and_yield(Gitlab::GithubImport::Client::Page.new([release_response, second_release], nil))
      allow(lease_context).to receive(:renew!) { calls << :renew }
      allow(release_reconciler).to receive(:execute) { |release| calls << release[:id] }

      service.execute(lease_context: lease_context)

      expect(calls).to eq([:renew, 601, :renew, 602])
    end

    it 'saves placeholder references before checkpointing each page' do
      stub_two_release_pages
      cursor_page_urls = []
      allow(Import::Sync::Repositories::ReconcileCursor).to receive(:load_placeholder_references!)
        .with(repository.project, repository_id: repository.id) { cursor_page_urls << persisted_cursor['page_url'] }

      service.execute(lease_context: lease_context)

      expect(cursor_page_urls).to eq([nil, page_two_url])
    end

    it 'continues a multi-page pass in a follow-up job without removing deleted releases again' do
      stub_const("#{described_class}::MAX_PROVIDER_PAGES_PER_INVOCATION", 1)
      stub_two_release_pages

      expect(service.execute(lease_context: lease_context)).to eq(applied_domains: [], follow_up: true)
      expect(persisted_cursor).to include('generation' => 2, 'phase' => 'releases', 'page_url' => page_two_url)
      expect(releases_state).to have_attributes(synced_generation: 1, state: 'running')
      expect(release_reconciler).not_to have_received(:execute).with(second_release)

      expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
      expect(release_reconciler).to have_received(:execute).with(release_response).once
      expect(release_reconciler).to have_received(:execute).with(second_release).once
      expect(release_remover).to have_received(:execute).once
      expect(releases_state.reload).to have_attributes(synced_generation: 2, state: 'current', cursor: nil)
    end

    it 'finishes a pass whose last page uses the whole page budget' do
      stub_const("#{described_class}::MAX_PROVIDER_PAGES_PER_INVOCATION", 2)
      stub_two_release_pages

      expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
    end

    it 'skips a release that GitLab rejects and finishes the pass' do
      rejected_record = Release.new.tap { |release| release.errors.add(:tag, :blank) }
      allow(release_reconciler).to receive(:execute).with(release_response)
        .and_raise(ActiveRecord::RecordInvalid.new(rejected_record))
      allow(client).to receive(:each_page)
        .with(:releases, nil, 'example/connected', {})
        .and_yield(Gitlab::GithubImport::Client::Page.new([release_response, second_release], nil))

      expect(Gitlab::GithubImport::Logger).to receive(:warn)
        .with(hash_including(kind: :release, provider_object_xid: 601))

      expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
      expect(release_reconciler).to have_received(:execute).with(second_release)
      expect(releases_state.reload).to have_attributes(synced_generation: 2, state: 'current')
    end

    it 'finishes its generation and asks for a follow-up when a newer one arrived meanwhile' do
      allow(release_reconciler).to receive(:execute) { releases_state.update!(desired_generation: 3) }

      expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: true)
      expect(releases_state.reload).to have_attributes(
        desired_generation: 3, synced_generation: 2, state: 'pending', cursor: nil
      )
    end

    context 'when there is nothing to apply' do
      it 'does nothing when GitHub updates are not active' do
        repository.update!(authority_state: :gitlab_canonical)

        expect(service.execute(lease_context: lease_context)).to eq(applied_domains: [], follow_up: false)
        expect(client).not_to have_received(:each_page)
        expect(releases_state.reload).to have_attributes(state: 'pending', synced_generation: 1)
      end

      it 'does nothing when the domain is already current' do
        releases_state.update!(synced_generation: 2, state: :current)

        expect(service.execute(lease_context: lease_context)).to eq(applied_domains: [], follow_up: false)
        expect(client).not_to have_received(:each_page)
        expect(release_remover).not_to have_received(:execute)
      end
    end

    context 'when running the final pass of a stop' do
      let(:authority_state) { :cutting_over }
      let(:allow_cutover) { true }

      it 'reconciles the releases' do
        expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
      end
    end

    it 'creates the releases state of a repository that synced before the domain existed' do
      releases_state.destroy!

      expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
      expect(repository.sync_states.find_by!(domain: :releases))
        .to have_attributes(synced_generation: 1, desired_generation: 1, state: 'current')
    end

    context 'when the persisted cursor cannot be used' do
      it 'discards an unreadable cursor, logs it without its contents and restarts the pass' do
        releases_state.update!(cursor: '{"generation":1')

        expect(Gitlab::GithubImport::Logger).to receive(:warn).with(
          message: 'discarding invalid GitHub release cursor',
          import_sync_repository_id: repository.id,
          Labkit::Fields::GL_PROJECT_ID => repository.project.id,
          domain: 'releases'
        )

        expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
        expect(release_remover).to have_received(:execute)
      end

      it 'discards a leftover cursor from a finished generation and restarts the pass' do
        releases_state.update!(
          cursor: Gitlab::Json.generate(
            generation: 1, started_at: 1.day.ago.iso8601(6), since: nil, phase: 'releases', page_url: page_two_url
          )
        )

        service.execute(lease_context: lease_context)

        expect(client).to have_received(:each_page).with(:releases, nil, 'example/connected', {})
        expect(release_remover).to have_received(:execute)
      end
    end

    it 'refuses to complete a pass whose cursor another writer replaced' do
      allow(release_reconciler).to receive(:execute) do
        releases_state.reload.update!(
          desired_generation: 3,
          cursor: releases_state.cursor.sub('"generation":2', '"generation":3')
        )
      end

      expect { service.execute(lease_context: lease_context) }
        .to raise_error(Import::Sync::Errors::StaleApplicationError,
          'GitHub release progress changed during reconciliation')

      expect(releases_state.reload.synced_generation).to eq(1)
    end

    it 'does not advance the generation when the cursor changed before the final write' do
      allow(service).to receive(:apply_success).and_wrap_original do |original, target|
        releases_state.reload.update!(cursor: nil)
        original.call(target)
      end

      expect { service.execute(lease_context: lease_context) }
        .to raise_error(Import::Sync::Errors::StaleApplicationError, /before checkpointing/)

      expect(releases_state.reload.synced_generation).to eq(1)
    end

    it 'does not advance the generation when the application generation changes before the final write' do
      allow(service).to receive(:apply_success).and_wrap_original do |original, target|
        repository.update!(application_generation: application_generation + 1)
        original.call(target)
      end

      expect { service.execute(lease_context: lease_context) }
        .to raise_error(Import::Sync::Errors::StaleApplicationError, /while releases were being applied/)

      expect(releases_state.reload).to have_attributes(synced_generation: 1, state: 'degraded')
    end

    context 'when the pass fails' do
      it 'records the failure without provider details, keeps the cursor and logs the domain', :aggregate_failures do
        allow(release_reconciler).to receive(:execute).and_raise(StandardError, 'secret provider detail')

        expect(Gitlab::GithubImport::Logger).to receive(:warn).with(
          message: 'GitHub release reconciliation failed',
          import_sync_repository_id: repository.id,
          Labkit::Fields::GL_PROJECT_ID => repository.project.id,
          Labkit::Fields::ERROR_TYPE => 'StandardError',
          domain: 'releases',
          last_error_code: 'github_releases_update_failed',
          health_state: 'degraded'
        )

        expect { service.execute(lease_context: lease_context) }.to raise_error(StandardError)

        expect(releases_state.reload).to have_attributes(
          synced_generation: 1,
          state: 'degraded',
          last_error_code: 'github_releases_update_failed',
          last_error_message: 'GitHub release update failed'
        )
        expect(persisted_cursor).to include('phase' => 'releases', 'page_url' => nil)
      end

      it 'marks the domain delayed on a rate limit and resumes from the saved page' do
        stub_const("#{described_class}::MAX_PROVIDER_PAGES_PER_INVOCATION", 10)
        allow(client).to receive(:each_page)
          .with(:releases, nil, 'example/connected', {}) do |*_args, &block|
            block.call(Gitlab::GithubImport::Client::Page.new([release_response], nil, page_two_url))
            raise Gitlab::GithubImport::RateLimitError, 'rate limited'
          end
        allow(client).to receive(:each_page)
          .with(:releases, page_two_url, 'example/connected', {})
          .and_yield(Gitlab::GithubImport::Client::Page.new([second_release], page_two_url, nil))

        expect { service.execute(lease_context: lease_context) }.to raise_error(Gitlab::GithubImport::RateLimitError)
        expect(releases_state.reload).to have_attributes(state: 'delayed', last_error_code: 'github_rate_limited')
        expect(persisted_cursor).to include('page_url' => page_two_url)

        expect(service.execute(lease_context: lease_context)).to eq(applied_domains: %w[releases], follow_up: false)
        expect(release_remover).to have_received(:execute).once
        expect(releases_state.reload).to have_attributes(synced_generation: 2, state: 'current', last_error_code: nil)
      end

      it 'does not record a failure when the domain is not running' do
        allow(service).to receive(:prepare_target).and_raise(StandardError)

        expect { service.execute(lease_context: lease_context) }.to raise_error(StandardError)

        expect(releases_state.reload).to have_attributes(state: 'pending', last_error_code: nil)
      end

      it 'writes no state when the lease was already lost at the start' do
        allow(lease_context).to receive(:verify_repository!)
          .and_raise(Import::Sync::Repositories::ApplicationLease::LostLeaseError)

        expect { service.execute(lease_context: lease_context) }
          .to raise_error(Import::Sync::Repositories::ApplicationLease::LostLeaseError)

        expect(releases_state.reload).to have_attributes(state: 'pending', cursor: nil, synced_generation: 1)
      end
    end

    context 'when the initial import already brought in the release', :clean_gitlab_redis_shared_state do
      let_it_be_with_reload(:project) { create(:project, :repository, :github_import, :import_user_mapping_enabled) }

      let(:authority_state) { :provisioning }
      let(:repository) do
        create(:import_sync_repository, :oauth, project: project, authority_state: authority_state,
          application_generation: application_generation, provider_full_name: 'example/connected')
      end

      let(:github_release) do
        { id: 601, tag_name: 'v1.0', name: 'One', body: 'Release notes', created_at: Time.utc(2026, 8, 20, 9),
          published_at: Time.utc(2026, 8, 20, 9), updated_at: Time.utc(2026, 8, 25, 11), author: nil }
      end

      before do
        project.build_or_assign_import_data(
          data: { 'optional_stages' => { 'continuous_sync' => true }, 'user_contribution_mapping_enabled' => true }
        ).save!
        allow(Import::Sync::Repositories::WorkItems::ReconcileReleaseService).to receive(:new).and_call_original
        allow(Import::Sync::Repositories::WorkItems::RemoveDeletedReleasesService).to receive(:new).and_call_original
        allow(client).to receive_messages(releases: [github_release], web_endpoint: 'https://github.com/')
        [[:releases, nil, 'example/connected', {}], [:releases, nil, 'example/connected']].each do |args|
          allow(client).to receive(:each_page).with(*args)
            .and_yield(Gitlab::GithubImport::Client::Page.new([github_release], nil))
        end
        Gitlab::GithubImport::Importer::ReleasesImporter.new(project, client).execute
        repository.update!(authority_state: :provider_canonical)
      end

      it 'changes neither the release nor its mapping' do
        release = project.releases.find_by!(tag: 'v1.0')
        mapping = Import::Sync::ExternalObject.find_by!(release: release)
        snapshots = [release, mapping].map(&:attributes)

        expect { service.execute(lease_context: lease_context) }
          .to not_change { Release.count }
          .and not_change { Import::Sync::ExternalObject.count }

        expect([release, mapping].map { |record| record.reload.attributes }).to eq(snapshots)
        expect(releases_state.reload).to have_attributes(synced_generation: 2, state: 'current')
      end
    end
  end
end
