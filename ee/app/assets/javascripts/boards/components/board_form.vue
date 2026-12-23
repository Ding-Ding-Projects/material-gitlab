<script>
import { fullLabelId } from '~/boards/boards_util';
import BoardFormFoss from '~/boards/components/board_form.vue';
import { TYPENAME_USER } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';

import createEpicBoardMutation from '../graphql/epic_board_create.mutation.graphql';
import destroyEpicBoardMutation from '../graphql/epic_board_destroy.mutation.graphql';
import updateEpicBoardMutation from '../graphql/epic_board_update.mutation.graphql';

// This is a false violation of @gitlab/no-runtime-template-compiler, since it
// extends a valid Vue single file component.
// eslint-disable-next-line @gitlab/no-runtime-template-compiler
export default {
  name: 'BoardForm',
  extends: BoardFormFoss,
  inject: ['isIssueBoard', 'isEpicBoard'],
  computed: {
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardFormFoss` which uses `currentMutation` internally
    currentMutation() {
      if (!this.isEpicBoard) {
        return BoardFormFoss.computed.currentMutation.call(this);
      }

      return this.board.id ? updateEpicBoardMutation : createEpicBoardMutation;
    },
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardFormFoss` which uses `deleteMutation` internally
    deleteMutation() {
      return this.isEpicBoard
        ? destroyEpicBoardMutation
        : BoardFormFoss.computed.deleteMutation.call(this);
    },
    issueBoardScopeMutationVariables() {
      return {
        weight: this.board.weight,
        assigneeId: this.board.assignee?.id
          ? convertToGraphQLId(TYPENAME_USER, this.board.assignee.id)
          : null,
        milestoneId: this.board.milestone?.id || null,
        iterationId: this.board.iteration?.id || null,
        iterationCadenceId: this.board.iterationCadenceId || null,
      };
    },
    boardScopeMutationVariables() {
      return {
        labelIds: this.board.labels.map((label) => fullLabelId(label)),
        ...(this.isIssueBoard && this.issueBoardScopeMutationVariables),
      };
    },
    // eslint-disable-next-line vue/no-unused-properties -- This component inherits from `BoardFormFoss` which uses `mutationVariables` internally
    mutationVariables() {
      return {
        ...this.baseMutationVariables,
        ...(this.scopedIssueBoardFeatureEnabled || this.isEpicBoard
          ? this.boardScopeMutationVariables
          : {}),
      };
    },
  },
};
</script>
