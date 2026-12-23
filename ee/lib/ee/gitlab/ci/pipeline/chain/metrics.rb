# frozen_string_literal: true

module EE
  module Gitlab
    module Ci
      module Pipeline
        module Chain
          module Metrics
            extend ::Gitlab::Utils::Override
            include ::Gitlab::Loggable

            override :perform!
            def perform!
              super

              # Here, not where the scripts are built: that runs before workflow:rules and the save, and some
              # configs get the scripts but keep no job that can run them (Windows, `run:` or trigger jobs only).
              record_dependency_firewall_job_proxy_injection
            end

            private

            def record_dependency_firewall_job_proxy_injection
              scripts = command.pipeline_policy_context.built_dependency_firewall_job_proxy_scripts
              return unless scripts

              job_count = dependency_firewall_job_proxy_job_count(scripts[:before_script].first)
              return if job_count == 0

              project = pipeline.project
              enforced = ::Security::DependencyFirewall::Availability.enforced_for?(project)

              ::Gitlab::AppJsonLogger.info(build_structured_payload_labkit(
                event: 'dependency_firewall_job_proxy_injected',
                ::Labkit::Fields::GL_PIPELINE_ID => pipeline.id,
                ::Labkit::Fields::GL_PROJECT_ID => project.id,
                ::Labkit::Fields::GL_ROOT_NAMESPACE_ID => project.root_ancestor.id,
                pipeline_source: pipeline.source,
                ref: pipeline.ref,
                merge_request_id: pipeline.merge_request_id,
                job_count: job_count,
                enforced: enforced
              ))

              ::Gitlab::Metrics.counter(
                :gitlab_dependency_firewall_job_proxy_injections_total,
                'Created pipelines with at least one job that gets the Dependency Firewall job proxy'
              ).increment({ enforced: enforced.to_s })
            rescue StandardError => e
              # After the save: raising here would leave the pipeline `created`, never processed.
              ::Gitlab::ErrorTracking.track_exception(e, project_id: pipeline.project_id)
            end

            # @note Counts the jobs held in memory from Populate, so it runs no query.
            def dependency_firewall_job_proxy_job_count(proxy_script)
              pipeline.stages.sum do |stage|
                stage.statuses.count { |job| Array(job.options[:before_script]).include?(proxy_script) }
              end
            end
          end
        end
      end
    end
  end
end
