# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::PipelineCreationMetricsWorker, feature_category: :continuous_integration do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user) }
  let_it_be(:pipeline) { create(:ci_pipeline, project: project, user: user) }
  let_it_be(:stage) { create(:ci_stage, pipeline: pipeline, project: project) }

  describe '#perform' do
    subject(:perform) { described_class.new.perform(pipeline.id) }

    context 'when pipeline exists' do
      context 'when pipeline has builds' do
        let_it_be(:build1) do
          create(:ci_build, pipeline: pipeline, ci_stage: stage, project: project, name: 'rspec', user: user)
        end

        let_it_be(:build2) do
          create(:ci_build, pipeline: pipeline, ci_stage: stage, project: project, name: 'rubocop', user: user)
        end

        before do
          pipeline.builds.reload
        end

        it 'tracks build creation events' do
          expect { perform }
            .to trigger_internal_events('create_ci_build').twice
        end
      end

      context 'when pipeline has several builds', :clean_gitlab_redis_shared_state do
        let(:several_pipeline) { create(:ci_pipeline, project: project, user: user) }
        let(:several_stage) { create(:ci_stage, pipeline: several_pipeline, project: project) }

        def create_builds(count)
          create_list(:ci_build, count,
            pipeline: several_pipeline, ci_stage: several_stage, project: project, user: user)
        end

        def perform_for_several
          described_class.new.perform(several_pipeline.id)
        end

        def create_ci_build_counters
          Gitlab::Redis::SharedState.with do |redis|
            redis.scan_each(match: '{event_counters}_create_ci_build*').index_with { |key| redis.get(key).to_i }
          end
        end

        it 'increments the create_ci_build counters once per build' do
          create_builds(4)

          expect { perform_for_several }
            .to trigger_internal_events('create_ci_build').exactly(4).times

          counters = create_ci_build_counters
          expect(counters.size).to eq(2)
          expect(counters.values).to all(eq(4))
        end

        it 'does not write the event counters once per build' do
          create_builds(1)
          perform_for_several

          control = RedisCommands::Recorder.new(pattern: 'event_counters') { perform_for_several }

          create_builds(3)

          recorder = RedisCommands::Recorder.new(pattern: 'event_counters') { perform_for_several }

          expect(recorder).not_to exceed_redis_calls_limit(control.count)
        end

        it 'does not write the event counters once per batch' do
          create_builds(6)

          control = RedisCommands::Recorder.new(pattern: 'event_counters') { perform_for_several }

          stub_const("#{described_class}::BUILD_BATCH_SIZE", 2)

          recorder = RedisCommands::Recorder.new(pattern: 'event_counters') { perform_for_several }

          expect(recorder).not_to exceed_redis_calls_limit(control.count)
        end
      end

      context 'when pipeline has builds with id_tokens' do
        let_it_be(:build_with_tokens) do
          create(:ci_build, pipeline: pipeline, ci_stage: stage, project: project,
            user: user, id_tokens: { 'ID_TOKEN_1' => { aud: 'developers' } })
        end

        before do
          pipeline.builds.reload
        end

        it 'tracks id_tokens usage' do
          expect(::Gitlab::UsageDataCounters::HLLRedisCounter)
            .to receive(:track_event)
            .with('i_ci_secrets_management_id_tokens_build_created', values: [user.id])

          perform
        end

        it 'tracks Snowplow event for id_tokens' do
          perform

          expect_snowplow_event(
            category: 'Ci::Build',
            action: 'create_id_tokens',
            namespace: build_with_tokens.namespace,
            user: user,
            label: 'redis_hll_counters.ci_secrets_management.i_ci_secrets_management_id_tokens_build_created_monthly',
            ultimate_namespace_id: build_with_tokens.namespace.root_ancestor.id,
            context: [Gitlab::Tracking::ServicePingContext.new(
              data_source: :redis_hll,
              event: 'i_ci_secrets_management_id_tokens_build_created'
            ).to_context.to_json]
          )
        end
      end

      context 'when pipeline has builds with id_tokens that have no user' do
        let_it_be(:build_without_user) do
          create(:ci_build, pipeline: pipeline, ci_stage: stage, project: project,
            user: nil, id_tokens: { 'ID_TOKEN_1' => { aud: 'developers' } })
        end

        it 'does not track the id_tokens HLL event' do
          expect(::Gitlab::UsageDataCounters::HLLRedisCounter).not_to receive(:track_event)

          perform
        end
      end

      context 'when pipeline has more builds than one batch', :clean_gitlab_redis_shared_state do
        let_it_be(:users) { create_list(:user, 3) }
        let(:batched_pipeline) { create(:ci_pipeline, project: project, user: user) }
        let(:batched_stage) { create(:ci_stage, pipeline: batched_pipeline, project: project) }
        let(:id_tokens) { { 'ID_TOKEN_1' => { aud: 'developers' } } }

        subject(:perform_batched) { described_class.new.perform(batched_pipeline.id) }

        before do
          stub_const("#{described_class}::BUILD_BATCH_SIZE", 2)

          create_list(:ci_build, 3, pipeline: batched_pipeline, ci_stage: batched_stage, project: project, user: user)

          [users[0], users[1], users[0], users[2], users[1]].each do |token_user|
            create(:ci_build, pipeline: batched_pipeline, ci_stage: batched_stage, project: project,
              user: token_user, id_tokens: id_tokens)
          end
        end

        it 'tracks the create_ci_build event for every build' do
          expect { perform_batched }.to trigger_internal_events('create_ci_build').exactly(8).times
        end

        it 'tracks a Snowplow event for every build with id_tokens' do
          expect(Gitlab::Tracking)
            .to receive(:event)
            .with('Ci::Build', 'create_id_tokens', hash_including(namespace: project.namespace))
            .exactly(5).times

          perform_batched
        end

        it 'tracks the distinct user ids in a single HLL call' do
          expect(::Gitlab::UsageDataCounters::HLLRedisCounter)
            .to receive(:track_event)
            .with('i_ci_secrets_management_id_tokens_build_created', values: match_array(users.map(&:id)))
            .once

          perform_batched
        end
      end

      context 'when preloading builds across several batches', :clean_gitlab_redis_shared_state do
        before do
          stub_const("#{described_class}::BUILD_BATCH_SIZE", 3)
        end

        def create_pipeline_with_builds(count)
          new_pipeline = create(:ci_pipeline, project: project, user: user)
          new_stage = create(:ci_stage, pipeline: new_pipeline, project: project)

          count.times do
            create(:ci_build, pipeline: new_pipeline, ci_stage: new_stage, project: create(:project),
              user: create(:user), id_tokens: { 'ID_TOKEN_1' => { aud: 'developers' } })
          end

          new_pipeline
        end

        it 'does not run queries per build when both pipelines span two batches' do
          control_pipeline = create_pipeline_with_builds(4)
          control = ActiveRecord::QueryRecorder.new { described_class.new.perform(control_pipeline.id) }

          larger_pipeline = create_pipeline_with_builds(6)

          expect { described_class.new.perform(larger_pipeline.id) }.not_to exceed_query_limit(control)
        end
      end

      context 'when pipeline has no builds' do
        let_it_be(:empty_pipeline) { create(:ci_pipeline, project: project, user: user) }

        it 'does not track any build events' do
          expect(Gitlab::InternalEvents).not_to receive(:track_event).with('create_ci_build', anything)

          described_class.new.perform(empty_pipeline.id)
        end
      end
    end

    context 'when pipeline does not exist' do
      it 'does not track anything' do
        expect(Gitlab::InternalEvents).not_to receive(:track_event)

        described_class.new.perform(non_existing_record_id)
      end
    end

    context 'when tracking pipeline metrics' do
      context 'when pipeline has a name', :snowplow do
        it 'tracks snowplow event' do
          issue_url = 'https://gitlab.com/gitlab-org/gitlab/-/issues/424281'
          allow_cross_database_modification_within_transaction(url: issue_url) do
            pipeline.pipeline_metadata = build(:ci_pipeline_metadata, name: 'My Pipeline')
            perform
          end

          expect_snowplow_event(
            category: 'Gitlab::Ci::Pipeline::Chain::Metrics',
            action: 'create_pipeline_with_name',
            project: pipeline.project,
            user: pipeline.user,
            namespace: pipeline.project.namespace
          )
        end
      end

      context 'when pipeline has no name', :snowplow do
        it 'does not track snowplow event' do
          perform

          expect_no_snowplow_event(
            category: 'Gitlab::Ci::Pipeline::Chain::Metrics',
            action: 'create_pipeline_with_name'
          )
        end
      end
    end

    context 'when tracking inputs usage' do
      subject(:perform) { described_class.new.perform(pipeline.id, 3) }

      it 'tracks internal event with count' do
        expect { perform }
          .to trigger_internal_events('create_pipeline_with_inputs')
          .with(
            project: pipeline.project,
            user: pipeline.user
          )
      end

      context 'when inputs_count is nil' do
        subject(:perform) { described_class.new.perform(pipeline.id, nil) }

        it 'does not track event' do
          expect { perform }
            .not_to trigger_internal_events('create_pipeline_with_inputs')
        end
      end

      context 'when inputs_count is zero' do
        subject(:perform) { described_class.new.perform(pipeline.id, 0) }

        it 'does not track event' do
          expect { perform }
            .not_to trigger_internal_events('create_pipeline_with_inputs')
        end
      end
    end

    context 'when tracking template usage' do
      let(:template_names) { ['Auto-DevOps.gitlab-ci.yml', 'Security/SAST.gitlab-ci.yml'] }

      subject(:perform) { described_class.new.perform(pipeline.id, nil, template_names) }

      it 'tracks each template' do
        template_names.each do |template|
          expect(Gitlab::UsageDataCounters::CiTemplateUniqueCounter)
            .to receive(:track_unique_project_event)
            .with(
              project: pipeline.project,
              template: template,
              config_source: pipeline.config_source,
              user: pipeline.user
            )
        end

        perform
      end

      context 'when template_names is nil' do
        subject(:perform) { described_class.new.perform(pipeline.id, nil, nil) }

        it 'does not track anything' do
          expect(Gitlab::UsageDataCounters::CiTemplateUniqueCounter)
            .not_to receive(:track_unique_project_event)

          perform
        end
      end

      context 'when template_names is empty' do
        subject(:perform) { described_class.new.perform(pipeline.id, nil, []) }

        it 'does not track anything' do
          expect(Gitlab::UsageDataCounters::CiTemplateUniqueCounter)
            .not_to receive(:track_unique_project_event)

          perform
        end
      end
    end

    context 'when tracking keyword usage' do
      let(:keyword_usage) { { 'run' => true, 'only' => true, 'except' => false } }

      subject(:perform) { described_class.new.perform(pipeline.id, nil, nil, keyword_usage) }

      it 'tracks only used keywords' do
        expect { perform }
          .to trigger_internal_events('use_run_keyword_in_cicd_yaml')
          .and trigger_internal_events('use_only_keyword_in_cicd_yaml')
          .and not_trigger_internal_events('use_except_keyword_in_cicd_yaml')
      end

      context 'when keyword_usage is nil' do
        subject(:perform) { described_class.new.perform(pipeline.id, nil, nil, nil) }

        it 'does not track anything' do
          expect(Gitlab::InternalEvents).not_to receive(:track_event).with(/use_.*_keyword_in_cicd_yaml/, anything)

          perform
        end
      end

      context 'when keyword_usage is empty' do
        subject(:perform) { described_class.new.perform(pipeline.id, nil, nil, {}) }

        it 'does not track anything' do
          expect(Gitlab::InternalEvents).not_to receive(:track_event).with(/use_.*_keyword_in_cicd_yaml/, anything)

          perform
        end
      end
    end
  end
end
