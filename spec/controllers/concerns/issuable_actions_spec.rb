# frozen_string_literal: true

require 'spec_helper'

RSpec.describe IssuableActions, feature_category: :team_planning do
  let(:project) { instance_double(Project) }
  let(:user) { instance_double(User) }
  let(:issuable) { instance_double(Issue) }
  let(:finder_params_for_issuable) { { project: project, target: issuable } }
  let(:notes_result) { [] }
  let(:discussion_serializer) { instance_double(DiscussionSerializer) }

  let(:controller) do
    klass = Class.new do
      attr_reader :current_user, :project, :issuable

      def self.before_action(action = nil, params = nil); end

      include IssuableActions

      def initialize(issuable, project, user, finder_params)
        @issuable = issuable
        @project = project
        @current_user = user
        @finder_params = finder_params
      end

      def finder_params_for_issuable
        @finder_params
      end

      def params
        {
          notes_filter: 1
        }
      end

      def prepare_notes_for_rendering(_notes)
        []
      end

      def render(options); end
    end

    klass.new(issuable, project, user, finder_params_for_issuable)
  end

  describe '#discussions' do
    before do
      allow(user).to receive(:set_notes_filter)
      allow(user).to receive(:user_preference)
      allow(discussion_serializer).to receive(:represent)
    end

    it 'instantiates and calls DiscussionsListService as expected' do
      paginator = instance_double(Gitlab::Pagination::Keyset::Paginator, has_next_page?: false)

      expect(Issuable::DiscussionsListService).to receive(:new).with(
        user, issuable, finder_params_for_issuable, preload_duo_associations: true
      ).and_return(
        instance_double(Issuable::DiscussionsListService, execute: notes_result, paginator: paginator)
      )

      expect(DiscussionSerializer).to receive(:new).and_return(discussion_serializer)

      controller.discussions
    end
  end
end
