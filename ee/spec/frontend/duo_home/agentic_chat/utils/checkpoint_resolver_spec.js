import { GENIE_CHAT_MODEL_ROLES } from 'ee/ai/constants';
import { findPrecedingUserMessage } from 'ee/duo_home/agentic_chat/utils/checkpoint_resolver';

const userMessage = (id, content = 'What is GitLab?', extra = {}) => ({
  id,
  message_id: id,
  role: GENIE_CHAT_MODEL_ROLES.user,
  content,
  ...extra,
});

const assistantMessage = (id, extra = {}) => ({
  id,
  message_id: id,
  role: GENIE_CHAT_MODEL_ROLES.assistant,
  content: 'An answer',
  ...extra,
});

describe('checkpoint_resolver', () => {
  describe('findPrecedingUserMessage', () => {
    it('skips clarification answers, which continue a turn rather than start one', () => {
      const messages = [
        userMessage('user-1'),
        assistantMessage('assistant-1'),
        userMessage('clarification', JSON.stringify({ message_sub_type: 'clarification_answer' })),
        assistantMessage('assistant-2'),
      ];

      expect(findPrecedingUserMessage(messages, 3).id).toBe('user-1');
    });

    it('returns null when no user message precedes the index', () => {
      expect(findPrecedingUserMessage([assistantMessage('assistant-1')], 1)).toBeNull();
    });
  });
});
