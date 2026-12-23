import { createTestingPinia } from '@pinia/testing';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initCommitWidget } from '~/rapid_diffs/app/init_commit_widget';
import { useMergeRequestVersions } from '~/merge_request/stores/merge_request_versions';

jest.mock('~/diffs/components/commit_widget.vue', () => ({
  name: 'CommitWidget',
  props: ['commit', 'collapsible', 'projectPath'],
  render(h) {
    return h('div', {
      attrs: {
        'data-testid': 'commit-widget',
        'data-commit-id': this.commit?.id,
        'data-collapsible': String(this.collapsible),
        'data-project-path': this.projectPath,
        'data-has-apollo': String(Boolean(this.$root.$options.apolloProvider)),
      },
    });
  },
}));

const findEl = () => document.querySelector('[data-commit-widget]');
const findWidget = () => document.querySelector('[data-testid="commit-widget"]');

describe('initCommitWidget', () => {
  const commit = { id: 'abc123', title: 'Fix bug', short_id: 'abc1' };

  beforeEach(() => {
    setHTMLFixture('<div data-commit-widget></div>');

    createTestingPinia({ stubActions: false });
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when the store has no commit', () => {
    beforeEach(() => {
      initCommitWidget(findEl());
    });

    it('does not render CommitWidget', () => {
      expect(findWidget()).toBeNull();
    });
  });

  describe('when the store has a commit', () => {
    beforeEach(() => {
      useMergeRequestVersions().setCommit(commit);

      initCommitWidget(findEl());
    });

    it('renders CommitWidget', () => {
      expect(findWidget()).not.toBeNull();
      expect(findWidget().dataset.commitId).toBe('abc123');
    });
  });

  it('passes collapsible=false to CommitWidget', () => {
    useMergeRequestVersions().setCommit(commit);

    initCommitWidget(findEl());

    expect(findWidget().dataset.collapsible).toBe('false');
  });

  it('passes the project path to CommitWidget', () => {
    useMergeRequestVersions().setCommit(commit);

    initCommitWidget(findEl(), 'gitlab-org/gitlab-test');

    expect(findWidget().dataset.projectPath).toBe('gitlab-org/gitlab-test');
  });

  it('gives CommitWidget an Apollo client for its session row', () => {
    useMergeRequestVersions().setCommit(commit);

    initCommitWidget(findEl());

    expect(findWidget().dataset.hasApollo).toBe('true');
  });
});
