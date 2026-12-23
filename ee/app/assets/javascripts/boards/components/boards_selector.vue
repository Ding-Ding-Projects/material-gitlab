<script>
import BoardsSelectorFoss from '~/boards/components/boards_selector.vue';
import Tracking from '~/tracking';
import epicBoardsQuery from '../graphql/epic_boards.query.graphql';
import { fullBoardId, fullEpicBoardId } from '../boards_util';

// This is a false violation of @gitlab/no-runtime-template-compiler, since it
// extends a valid Vue single file component.
// eslint-disable-next-line @gitlab/no-runtime-template-compiler
export default {
  name: 'BoardsSelector',
  extends: BoardsSelectorFoss,
  mixins: [Tracking.mixin()],
  inject: ['isEpicBoard'],
  // Work around a possible @vue/test-utils@2 bug, where `Wrapper#props()`
  // doesn't correctly traverse into the extended component's `props`.
  // See https://gitlab.com/gitlab-org/gitlab/-/issues/509355.
  props: BoardsSelectorFoss.props,
  computed: {
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardsSelectorFoss` which calls `showCreate()` internally
    showCreate() {
      return this.isEpicBoard || this.multipleIssueBoardsAvailable;
    },
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardsSelectorFoss` which uses `boardsQuery` internally
    boardsQuery() {
      return this.isEpicBoard ? epicBoardsQuery : this.issueBoardsQuery;
    },
  },
  methods: {
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardsSelectorFoss` which calls `fullBoardId()` internally
    fullBoardId(boardId) {
      return this.isEpicBoard ? fullEpicBoardId(boardId) : fullBoardId(boardId);
    },
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardsSelectorFoss` which calls `loadBoards()` internally
    loadBoards(toggleDropdown = true) {
      if (this.isEpicBoard) {
        this.track('click_dropdown', { label: 'board_switcher' });
      }

      BoardsSelectorFoss.methods.loadBoards.call(this, toggleDropdown);
    },
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardsSelectorFoss` which calls `loadRecentBoards()` internally
    loadRecentBoards() {
      if (!this.isEpicBoard) {
        BoardsSelectorFoss.methods.loadRecentBoards.call(this);
      }
    },
  },
};
</script>
