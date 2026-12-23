# frozen_string_literal: true

module Gitlab
  module MobileApp
    # Builds the `apple-app-site-association` document that lets iOS open
    # links to this instance in the GitLab mobile app (universal links).
    #
    # The app ID comes from the mobile push APNs settings in gitlab.yml
    # (`mobile_push.apns`), so an instance without them has no document.
    class AppleAppSiteAssociation
      # These lists mirror what the GitLab mobile app can show natively.
      # iOS uses the first component that matches a URL, so the exclusions
      # must stay ahead of the broader patterns they carve out of.
      EXCLUDED_PATHS = %w[
        /api/*
        /*/-/merge_requests/new*
        /*/-/merge_requests/*/edit*
        /*/-/merge_requests/*/conflicts*
        /*/-/issues/new*
        /*/-/issues/service_desk*
        /*/-/issues/incident/*
        /*/-/issues/*/edit*
        /*/-/issues/*/designs*
        /*/-/work_items/new*
        /*/-/work_items/views/*
        /*/-/work_items/*/edit*
        /*/-/work_items/*/designs*
        /*/-/epics/new*
        /*/-/epics/*/edit*
        /*/-/pipelines/new*
        /*/-/pipelines/charts*
        /*/-/pipelines/latest*
        /*/-/pipelines/*/latest
        /*/-/pipelines/settings*
        /*/-/jobs/artifacts/*
        /*/-/jobs/*/artifacts/*
        /*/-/jobs/*/raw
        /*/-/jobs/*/terminal*
        /*.diff
        /*.patch
      ].freeze

      INCLUDED_PATHS = %w[
        /*/-/merge_requests/?*
        /*/-/issues/?*
        /*/-/work_items/?*
        /*/-/epics/?*
        /*/-/commit/?*
        /*/-/pipelines/?*
        /*/-/jobs/?*
      ].freeze

      COMPONENTS = (
        EXCLUDED_PATHS.map { |path| { '/' => path, 'exclude' => true }.freeze } +
        INCLUDED_PATHS.map { |path| { '/' => path }.freeze }
      ).freeze

      def available?
        app_id.present?
      end

      def to_h
        {
          applinks: {
            details: [
              { appIDs: [app_id], components: COMPONENTS }
            ]
          }
        }
      end

      private

      def app_id
        return if team_id.blank? || topic.blank?

        "#{team_id}.#{topic}"
      end

      def team_id
        settings.team_id
      end

      def topic
        settings.topic
      end

      def settings
        Gitlab.config.mobile_push.apns
      end
    end
  end
end
