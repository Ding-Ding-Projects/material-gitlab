# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Email::Handler::CreateNoteHandler, feature_category: :shared do
  include_context 'email shared context'

  # `let_it_be` runs in `before_all` and cannot read `let`s, but it can read this local variable.
  jake_email = 'jake@example.com'

  let_it_be_with_reload(:user) { create(:user, email: jake_email) }
  let_it_be_with_reload(:project) { create(:project, :public, :repository) }
  let_it_be(:support_bot) { create(:support_bot) }

  let(:noteable)  { note.noteable }
  let(:note)      { create(:diff_note_on_merge_request, project: project) }
  let(:author_email) { jake_email }
  let(:to_address) { "reply+#{mail_key}@incoming.example.com" }
  # Carries no mail key, so `To` is the only header that resolves it unless a context adds one.
  let(:references) { '<issue_1@example.com>' }
  let(:reply_body) do
    <<~BODY
      I could not disagree more. I am obviously biased but adventure time is the
      greatest show ever created. Everyone should watch it.

      - Jake out
    BODY
  end

  let(:quoted_text) do
    <<~QUOTE
      On Sun, Jun 9, 2013 at 1:39 PM, eviltrout via Discourse Meta
      <#{to_address}> wrote:
      > eviltrout posted in 'Adventure Time Sux' on Discourse Meta:
      > hey guys everyone knows adventure time sucks!
      > Please visit this link to respond: http://localhost:3000/t/adventure-time-sux/1234/3
    QUOTE
  end

  let(:email_raw) do
    <<~EMAIL
      From: Jake the Dog <#{author_email}>
      To: #{to_address}
      Subject: re: [Discourse Meta] eviltrout posted in 'Adventure Time Sux'
      Message-ID: <message-1@example.com>
      In-Reply-To: <issue_1@example.com>
      References: #{references}

      #{reply_body}
      #{quoted_text}
    EMAIL
  end

  let!(:sent_notification) do
    SentNotification.record_note(note, user.id, { reply_key: mail_key })
  end

  before do
    stub_incoming_email_setting(enabled: true, address: "reply+%{key}@incoming.example.com")
    stub_config_setting(host: 'localhost')
  end

  it_behaves_like 'reply processing shared examples'

  it_behaves_like 'note handler shared examples' do
    let(:recipient) { sent_notification.recipient }

    let(:update_commands_only) do
      <<~EMAIL
        From: Jake the Dog <#{author_email}>
        To: #{to_address}
        Subject: re: [Discourse Meta] eviltrout posted in 'Adventure Time Sux'
        Message-ID: <message-1@example.com>
        In-Reply-To: <issue_1@example.com>
        References: #{references}

        /close

        #{quoted_text}
      EMAIL
    end

    let(:no_content) do
      <<~EMAIL
        From: Jake the Dog <#{author_email}>
        To: #{to_address}
        Subject: re: [Discourse Meta] eviltrout posted in 'Adventure Time Sux'
        Message-ID: <message-1@example.com>

        #{quoted_text}
      EMAIL
    end

    let(:commands_in_reply) do
      <<~EMAIL
        From: Jake the Dog <#{author_email}>
        To: #{to_address}
        Subject: re: [Discourse Meta] eviltrout posted in 'Adventure Time Sux'
        Message-ID: <message-1@example.com>
        In-Reply-To: <issue_1@example.com>
        References: #{references}

        Cool!

        /close
        /todo

        #{quoted_text}
      EMAIL
    end

    let(:with_quick_actions) do
      <<~EMAIL
        From: Jake the Dog <#{author_email}>
        To: #{to_address}
        Subject: re: [Discourse Meta] eviltrout posted in 'Adventure Time Sux'
        Message-ID: <message-1@example.com>
        In-Reply-To: <issue_1@example.com>
        References: #{references}

        #{reply_body}
        /close
        /title test

        #{quoted_text}
      EMAIL
    end
  end

  context 'when the recipient address does not include a mail key' do
    let(:to_address) { 'reply@incoming.example.com' }

    it 'raises a UnknownIncomingEmail' do
      expect { receiver.execute }.to raise_error(Gitlab::Email::UnknownIncomingEmail)
    end
  end

  context 'when the incoming email is from a different email address' do
    before do
      SentNotification
        .for(sent_notification.reply_key).update!(recipient: original_recipient)
    end

    context 'when the issue is not a Service Desk issue' do
      let_it_be(:original_recipient) { create(:user, email: 'john@example.org') }

      context 'with only one email address' do
        it 'raises a UserNotFoundError' do
          expect { receiver.execute }.to raise_error(Gitlab::Email::UserNotFoundError)
        end
      end

      context 'with a secondary verified email address' do
        let(:verified_email) { 'alan@example.com' }
        let(:author_email) { verified_email }

        before do
          create(:email, :confirmed, user: original_recipient, email: verified_email)
        end

        it 'does not raise a UserNotFoundError' do
          expect { receiver.execute }.not_to raise_error
        end
      end
    end

    context 'when the issue is a Service Desk issue' do
      let(:original_recipient) { support_bot }

      it 'does not raise a UserNotFoundError' do
        expect { receiver.execute }.not_to raise_error
      end
    end
  end

  context 'when mail key has the wrong format' do
    let(:to_address) { 'reply+QQd8df8370b7e95c5a49fbf86aeb2c93@incoming.example.com' }

    it 'raises a UnknownIncomingEmail' do
      expect { receiver.execute }.to raise_error(Gitlab::Email::UnknownIncomingEmail)
    end
  end

  context 'when no sent notification for the mail key could be found' do
    let(:sent_notification) { nil }

    it 'raises a SentNotificationNotFoundError' do
      expect { receiver.execute }.to raise_error(Gitlab::Email::SentNotificationNotFoundError)
    end
  end

  context 'when issue is confidential' do
    let_it_be_with_reload(:issue) { create(:issue, project: project) }
    let_it_be(:note) { create(:note, noteable: issue, project: project) }

    before do
      issue.update_attribute(:confidential, true)
    end

    it_behaves_like 'checks permissions on noteable examples'
  end

  shared_examples 'a reply to existing comment' do
    it 'creates a discussion' do
      expect { receiver.execute }.to change { noteable.notes.count }.by(1)
      new_note = noteable.notes.last

      expect(new_note.author).to eq(sent_notification.recipient)
      expect(new_note.position).to eq(note.position)
      expect(new_note.note).to include('I could not disagree more.')
      expect(new_note.in_reply_to?(note)).to be_truthy

      expect(new_note.discussion_id).to eq(note.discussion_id)
    end
  end

  # additional shared tests in :reply_processing_shared_examples
  context 'when everything is fine' do
    before do
      setup_attachment
    end

    it_behaves_like 'a reply to existing comment'

    it_behaves_like 'an incoming email handler that logs its execution' do
      let(:expected_log_namespace) { sent_notification.namespace }
      let(:expected_additional_log_data) { { Labkit::Fields::GL_SENT_NOTIFICATION_ID => sent_notification.id } }
    end

    context 'when sub-addressing is not supported' do
      before do
        stub_incoming_email_setting(enabled: true, address: nil)
      end

      shared_examples 'an email that contains a mail key' do |header|
        it "fetches the mail key from the #{header} header and creates a comment" do
          expect { receiver.execute }.to change { noteable.notes.count }.by(1)
          new_note = noteable.notes.last

          expect(new_note.author).to eq(sent_notification.recipient)
          expect(new_note.position).to eq(note.position)
          expect(new_note.note).to include('I could not disagree more.')
        end
      end

      context 'when mail key is in the References header' do
        let(:to_address) { 'reply@incoming.example.com' }
        let(:references) { "<reply-#{mail_key}@#{Gitlab.config.gitlab.host}> <issue_1@example.com>" }

        it_behaves_like 'an email that contains a mail key', 'References'
      end

      context 'when mail key is in the References header with a comma' do
        let(:to_address) { 'reply@incoming.example.com' }
        let(:references) do
          "<reply-#{mail_key}@#{Gitlab.config.gitlab.host}> <issue_1@example.com>,<exchange@example.com>"
        end

        it_behaves_like 'an email that contains a mail key', 'References'
      end
    end
  end

  context 'when email contains reply' do
    shared_examples 'no content message' do
      context 'when email contains quoted text only' do
        let(:reply_body) { "--\n" }
        let(:quoted_text) { "> quote line 1\n> quote line 2\n> quote line 3\n" }

        it 'raises an EmptyEmailError' do
          expect { receiver.execute }.to raise_error(Gitlab::Email::EmptyEmailError)
        end
      end

      context 'when email contains quoted text and quick commands only' do
        let(:reply_body) { "/close\n/todo\n" }

        it 'does not create a discussion' do
          expect { receiver.execute }.not_to change { noteable.notes.count }
        end
      end
    end

    context 'when noteable is not an issue' do
      let_it_be(:note) { create(:note_on_merge_request, project: project) }

      it_behaves_like 'no content message'

      context 'when email contains text, quoted text and quick commands' do
        let(:reply_body) { "Cool!\n\n/close\n/todo\n" }

        it 'creates a discussion without appended reply' do
          expect { receiver.execute }.to change { noteable.notes.count }.by(1)
          new_note = noteable.notes.last

          expect(new_note.note).not_to include('<details><summary>...</summary>')
        end
      end
    end

    context 'when noteable is an issue' do
      let_it_be(:note) { create(:note_on_issue, project: project) }

      it_behaves_like 'no content message'

      context 'when email contains text, quoted text and quick commands' do
        let(:reply_body) { "Cool!\n\n/close\n/todo\n" }

        it 'creates a discussion with appended reply' do
          expect { receiver.execute }.to change { noteable.notes.count }.by(1)
          new_note = noteable.notes.last

          expect(new_note.note).to include('<details><summary>...</summary>')
        end
      end
    end
  end

  context 'when the reply is from a user' do
    it_behaves_like 'an incoming email handler that rate limits note creation' do
      let(:rate_limited_author) { user }
      let(:rate_limited_external_author) { nil }
    end
  end

  context 'when note is not a discussion' do
    let(:note) { create(:note_on_merge_request, project: project) }

    it_behaves_like 'a reply to existing comment'
  end

  context 'when note is authored from external author for service desk' do
    before do
      SentNotification.for(mail_key).update!(recipient: support_bot)
    end

    context 'when the email body hides a quick action in a code span' do
      let_it_be(:noteable) { create(:issue, project: project) }
      let_it_be(:note) { create(:note, noteable: noteable, project: project) }

      let(:email_raw) do
        <<~EMAIL
          From: #{author_email}
          To: #{to_address}
          Subject: Re: Ticket

          /close ``
          `
          /close
          `
        EMAIL
      end

      before do
        allow(::ServiceDesk).to receive(:enabled?).with(project).and_return(true)
      end

      it 'does not execute the quick action' do
        expect { receiver.execute }.to change { noteable.notes.count }.by(1)

        expect(noteable.reload).to be_opened
      end
    end

    context 'when email contains text, quoted text and quick commands' do
      let(:reply_body) { "Cool!\n\n/close\n/todo\n" }

      it 'creates a discussion' do
        expect { receiver.execute }.to change { noteable.notes.count }.by(1)
      end

      it 'links external participant' do
        expect { receiver.execute }.to change { Notes::NoteMetadata.count }.by(1)

        new_note = noteable.notes.last

        expect(new_note.note_metadata.external_author).to eq(author_email)
        expect(new_note.note_metadata.namespace_id).to eq(new_note.project.project_namespace_id)
      end
    end

    it_behaves_like 'an incoming email handler that rate limits note creation' do
      let(:rate_limited_author) { support_bot }
      let(:rate_limited_external_author) { author_email }
    end
  end

  context 'when issue is closed' do
    let_it_be(:noteable) { create(:issue, :closed, :confidential, project: project) }
    let_it_be(:note) { create(:note, noteable: noteable, project: project) }

    context "when the send notification recipient is not a support bot" do
      before_all do
        project.add_developer(user)
      end

      let!(:sent_notification) do
        allow(::ServiceDesk).to receive(:enabled?).with(project).and_return(true)
        SentNotification.record_note(note, user.id, { reply_key: mail_key })
      end

      it 'does not reopen issue but adds comment' do
        # Only 1 from received email, no reopen note
        expect { receiver.execute }.to change { noteable.notes.count }.by(1)
        expect(noteable.reload).to be_closed
      end

      it 'does not create a reopen note' do
        initial_count = noteable.notes.count
        receiver.execute

        # Only the comment should be created, no reopen note
        expect(noteable.notes.count).to eq(initial_count + 1)
      end
    end

    context "when sent notification recipient is a support bot" do
      let!(:sent_notification) do
        allow(::ServiceDesk).to receive(:enabled?).with(project).and_return(true)
        SentNotification.record_note(note, support_bot.id)
      end

      let(:reply_address) { "support+#{sent_notification.partitioned_reply_key}@example.com" }
      let(:reopen_note) { noteable.notes.last }
      let(:email_raw) do
        <<~EMAIL
      From: from@example.com
      To: #{reply_address}
      Subject: Issue title

      Issue description
        EMAIL
      end

      before do
        stub_incoming_email_setting(enabled: true, address: 'support+%{key}@example.com')
      end

      it 'does not reopen issue but adds external participants comment' do
        # Only 1 from received email
        expect { receiver.execute }.to change { noteable.notes.count }.by(1)
        expect(noteable).to be_closed
      end

      context 'when noteable is a commit' do
        let!(:note) { create(:note_on_commit, project: project) }
        let!(:noteable) { note.noteable }

        let!(:sent_notification) do
          allow(::ServiceDesk).to receive(:enabled?).with(project).and_return(true)
          SentNotification.record_note(note, support_bot.id)
        end

        it 'does not reopen issue but adds external participants comment' do
          expect { receiver.execute }.to change { noteable.notes.count }.by(1)
        end
      end

      context 'when reopen_issue_on_external_participant_note is true' do
        shared_examples 'an automatically reopened issue' do
          it 'reopens issue, adds external participants comment and reopen comment' do
            # 1 from received email and 1 reopen comment
            expect { receiver.execute }.to change { noteable.notes.count }.by(2)
            expect(noteable.reset).to be_open

            expect(reopen_note).to be_confidential
            expect(reopen_note.author).to eq(support_bot)
            expect(reopen_note.note).to include(reopen_comment_body)
            expect(reopen_note.note).not_to include('/reopen')
            expect(noteable.resource_state_events.last).to have_attributes(state: 'reopened', user: support_bot)
          end
        end

        let_it_be(:settings) do
          create(:service_desk_setting, project: project, reopen_issue_on_external_participant_note: true)
        end

        let(:reopen_comment_body) do
          s_(
            "ServiceDesk|This issue has been reopened because it received a new comment from an external participant."
          )
        end

        it_behaves_like 'an automatically reopened issue'

        context 'when over the note creation rate limit' do
          before do
            allow_next_instance_of(Notes::CreateRateLimiter) do |rate_limiter|
              allow(rate_limiter).to receive(:throttled?).and_return(true)
            end
          end

          it 'does not add the comment or reopen the issue' do
            expect { receiver.execute }
              .to raise_error(Gitlab::Email::RateLimitedError)
              .and not_change { noteable.notes.count }

            expect(noteable.reset).to be_closed
          end
        end

        context 'when the issue stays closed after the reopen attempt' do
          before do
            allow_next_instance_of(Issues::ReopenService) do |service|
              allow(service).to receive(:execute)
            end
          end

          it 'adds the comment but no reopen note' do
            expect { receiver.execute }.to change { noteable.notes.count }.by(1)

            expect(noteable.reset).to be_closed
            expect(noteable.notes.last.note).not_to include(reopen_comment_body)
          end
        end

        it 'does not contain an assignee mention' do
          receiver.execute
          expect(reopen_note.note).not_to include("@")
        end

        context 'when issue is assigned to a user' do
          before do
            noteable.update!(assignees: [user])
          end

          it_behaves_like 'an automatically reopened issue'

          it 'contains an assignee mention' do
            receiver.execute
            expect(reopen_note.note).to include(user.to_reference)
          end
        end

        context 'when issue is assigned to multiple users' do
          let_it_be(:another_user) { create(:user) }

          before do
            noteable.update!(assignees: [user, another_user])
          end

          it_behaves_like 'an automatically reopened issue'

          it 'contains two assignee mentions' do
            receiver.execute
            expect(reopen_note.note).to include(user.to_reference)
            expect(reopen_note.note).to include(another_user.to_reference)
          end
        end
      end
    end
  end
end
