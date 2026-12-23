import { GENIE_CHAT_MODEL_ROLES } from 'ee/ai/constants';
import { isClarificationAnswerMessage } from 'ee/ai/duo_agentic_chat/utils/messages_utils';

/**
 * Deciding which checkpoint a send resumes from, kept out of the state manager so
 * it is exercised without mounting it. The Apollo reads and the component state
 * these work on stay in the caller; everything here is a pure function of the
 * transcript.
 */

// The nearest user message strictly before `fromIndex` that actually started a
// turn, skipping clarification answers the way `alternativesTransformer` does.
export function findPrecedingUserMessage(messages, fromIndex) {
  for (let i = fromIndex - 1; i >= 0; i -= 1) {
    const msg = messages[i];
    if (msg.role?.toLowerCase() !== GENIE_CHAT_MODEL_ROLES.user) continue;
    if (isClarificationAnswerMessage(msg)) continue;
    return msg;
  }
  return null;
}
