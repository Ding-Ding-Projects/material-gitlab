# frozen_string_literal: true

require 'gitlab/housekeeper/gitlab_client'
require 'gitlab/housekeeper/logger'

module Gitlab
  module Housekeeper
    class MergeRequestManager
      MERGE_STATUS_POLL_INTERVAL = 10
      MERGE_STATUS_TIMEOUT = 300
      PUSH_ATTEMPTS = 5
      APPROVAL_RESET_ATTEMPTS = 6
      PENDING_MERGE_STATUSES = %w[unchecked checking cannot_be_merged_recheck cannot_be_merged_rechecking].freeze

      def initialize(git:, target_branch:, push_when_approved:, push_when_conflict:)
        @git = git
        @target_branch = target_branch
        @push_when_approved = push_when_approved
        @push_when_conflict = push_when_conflict
      end

      def setup(change, branch_name, keep)
        merge_request, elapsed = checked_merge_request(branch_name)
        merge_request ||= create_or_update(change, branch_name, keep)
        change.mr_web_url = merge_request['web_url']
        change.merge_status = merge_request['merge_status']
        change.has_conflicts = change.merge_status == 'cannot_be_merged'

        return unless elapsed >= MERGE_STATUS_TIMEOUT && PENDING_MERGE_STATUSES.include?(change.merge_status)

        logger.warn("MR #{change.mr_web_url} merge status is still #{change.merge_status} after #{elapsed} seconds. " \
          'Conflict state is unknown; treating it as no conflict until the next run.')
      end

      def create_or_update(change, branch_name, keep)
        change.non_housekeeper_changes = gitlab_client.non_housekeeper_changes(**project_scope(branch_name))
        push = keep.should_push_code?(change, push_when_approved, push_when_conflict: push_when_conflict)
        logger.info("Push decision for #{branch_name}: merge_status=#{change.merge_status.inspect} " \
          "has_conflicts=#{change.has_conflicts} already_approved=#{change.already_approved?} push=#{push}")

        merge_request = existing_merge_request(branch_name) if push
        approved_reviewers = merge_request ? approved_people(merge_request) : []

        if push
          git.push(branch_name, change.push_options)
          change.pushed = true
        end

        result = gitlab_client.create_or_update_merge_request(change: change, **project_scope(branch_name))
        wait_for_push(branch_name) if merge_request
        rerequest_reset_reviews(change, merge_request, approved_reviewers) if approved_reviewers.any?
        result
      end

      def existing_merge_request(branch_name)
        gitlab_client.get_existing_merge_request(**project_scope(branch_name))
      end

      def closed_merge_request_exists?(branch_name)
        gitlab_client.closed_merge_request_exists?(**project_scope(branch_name))
      end

      private

      attr_reader :git, :target_branch, :push_when_approved, :push_when_conflict

      # @note Asking for the MR starts a background merge status recheck. Poll at a fixed interval up to the timeout
      #   because the conflict state is unknown until the recheck finishes.
      def checked_merge_request(branch_name)
        elapsed = 0

        loop do
          merge_request = existing_merge_request(branch_name)
          return [merge_request, elapsed] unless PENDING_MERGE_STATUSES.include?(merge_request&.dig('merge_status'))
          return [merge_request, elapsed] if elapsed >= MERGE_STATUS_TIMEOUT

          sleep(MERGE_STATUS_POLL_INTERVAL)
          elapsed += MERGE_STATUS_POLL_INTERVAL
        end
      end

      # @note GitLab updates the MR's diff from a push in a background job, and syncs its approval rules after that, so
      #   retry with backoff for about 30 seconds.
      def wait_for_push(branch_name)
        pushed_sha = git.head_sha(branch_name)

        PUSH_ATTEMPTS.times do |attempt|
          sleep(2**attempt) if attempt.positive?
          break if existing_merge_request(branch_name)&.dig('sha') == pushed_sha
        end
      end

      # @note GitLab resets approvals on a push in a background job, after about 10 seconds, so retry with backoff for
      #   about a minute. It resets them all at once, but keeps approvals whose diff didn't change. The MR is already
      #   updated, so a failure here must not stop the other changes.
      def rerequest_reset_reviews(change, merge_request, approved_reviewers)
        reset_reviewers = []

        APPROVAL_RESET_ATTEMPTS.times do |attempt|
          sleep(2**attempt) if attempt.positive?
          states = reviewer_states(merge_request)
          reset_reviewers = approved_reviewers.select { |username| states[username] == 'unapproved' }
          break if reset_reviewers.any? || approved_reviewers.none? { |username| states[username] == 'approved' }
        end

        return if reset_reviewers.empty?

        change.approvals_reset = true

        gitlab_client.request_review(
          target_project_id: target_project_id,
          iid: merge_request['iid'],
          usernames: reset_reviewers
        )
      rescue GitlabClient::Error => e
        logger.warn("Requesting a new review failed: #{e.message}")
      end

      # @note Returns usernames, without bots. The re-request is best effort, so a failure here asks no one.
      def approved_people(merge_request)
        reviewers(merge_request).filter_map do |reviewer|
          user = reviewer['user']
          user['username'] if reviewer['state'] == 'approved' && !gitlab_client.bot?(user)
        end
      rescue GitlabClient::Error => e
        logger.warn("Reading the reviewers failed: #{e.message}")
        []
      end

      def reviewer_states(merge_request)
        reviewers(merge_request).to_h { |reviewer| [reviewer.dig('user', 'username'), reviewer['state']] }
      end

      def reviewers(merge_request)
        gitlab_client.merge_request_reviewers(target_project_id: target_project_id, iid: merge_request['iid'])
      end

      def gitlab_client
        @gitlab_client ||= GitlabClient.new
      end

      def logger
        @logger ||= Logger.new($stdout)
      end

      def project_scope(branch_name)
        {
          source_project_id: fork_project_id,
          source_branch: branch_name,
          target_branch: target_branch,
          target_project_id: target_project_id
        }
      end

      def fork_project_id
        ENV.fetch('HOUSEKEEPER_FORK_PROJECT_ID', target_project_id)
      end

      def target_project_id
        ENV.fetch('HOUSEKEEPER_TARGET_PROJECT_ID')
      end
    end
  end
end
