import { CHAT_MESSAGE_TYPES, GENIE_CHAT_MODEL_ROLES } from 'ee/ai/constants';
import { MESSAGE_SUB_TYPE_CLARIFICATION_ANSWER } from '../constants';

export const getMessagesToProcess = (messages, lastProcessedMessageId) => {
  if (!messages || messages.length === 0) {
    return {
      toProcess: [],
      lastProcessedMessageId: null,
    };
  }

  // First run or log shrank (truncate / reset): process everything.
  const isFirstRunOrReset = lastProcessedMessageId === null;
  let startIndex;
  if (isFirstRunOrReset) {
    startIndex = 0;
  } else {
    startIndex = messages.findIndex((msg) => msg.message_id === lastProcessedMessageId);
    if (startIndex === -1) {
      startIndex = 0;
    }
  }

  const toProcess = messages.slice(startIndex);

  return {
    toProcess,
    lastProcessedMessageId: messages.at(-1).message_id,
  };
};

// Mirrors duo-ui's own isUserMessage, down to the lowercasing, which the package does
// not export: a caller that disagrees with duo-ui about which messages are the user's
// silently fails to override the bubble duo-ui renders for them.
export const isUserMessage = (message) =>
  message?.role?.toLowerCase() === GENIE_CHAT_MODEL_ROLES.user ||
  message?.message_type?.toLowerCase() === GENIE_CHAT_MODEL_ROLES.user;

// A clarification answer is user-authored but continues the turn that asked the
// question rather than starting a new one.
export const isClarificationAnswerMessage = (message) => {
  if (typeof message?.content !== 'string') return false;
  try {
    return JSON.parse(message.content)?.message_sub_type === MESSAGE_SUB_TYPE_CLARIFICATION_ANSWER;
  } catch {
    return false;
  }
};

// A tool call the agent has put to the user, which duo-ui routes to its
// MessageToolApproval card. Whether the card is still actionable depends on where
// the message sits in the log, so that part is left to the caller.
export const isToolApprovalRequest = (message) =>
  message?.message_type === CHAT_MESSAGE_TYPES.request && Boolean(message?.tool_info);
