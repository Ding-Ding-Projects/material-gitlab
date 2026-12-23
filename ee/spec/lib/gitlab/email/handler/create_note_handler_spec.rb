# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Email::Handler::CreateNoteHandler, feature_category: :portfolio_management do
  include_context 'email shared context'

  before do
    stub_incoming_email_setting(enabled: true, address: "reply+%{key}@incoming.example.com")
    stub_config_setting(host: 'localhost')
    stub_licensed_features(epics: true)
    group.add_developer(user)
  end

  let(:author_email) { 'jake@example.com' }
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

  let(:group) { create(:group) }
  let(:user) { create(:user, email: author_email) }
  let(:noteable) { create(:epic, group: group) }
  let(:note) { create(:note, project: nil, noteable: noteable) }

  let!(:sent_notification) do
    SentNotification.record_note(note, user.id, { reply_key: mail_key })
  end

  context "when the note could not be saved" do
    before do
      # https://gitlab.com/gitlab-org/gitlab/-/merge_requests/56711#note_551958817
      allow_any_instance_of(Note).to receive(:persisted?).and_return(false) # rubocop:disable RSpec/AnyInstanceOf
    end

    it "raises an InvalidNoteError" do
      expect { receiver.execute }.to raise_error(Gitlab::Email::InvalidNoteError)
    end
  end

  context 'when the note contains quick actions' do
    let(:reply_body) { "Cool!\n\n/close\n/todo\n" }

    context 'and current user cannot update the noteable' do
      it 'only executes the commands that the user can perform' do
        expect { receiver.execute }
          .to change { noteable.notes.user.count }.by(1)
      end
    end

    context 'and current user can update noteable' do
      before do
        group.add_developer(user)
      end

      it 'posts a note and updates the noteable' do
        expect(TodoService.new.todo_exist?(noteable, user)).to be_falsy

        expect { receiver.execute }
          .to change { noteable.notes.user.count }.by(1)
      end
    end
  end

  context "when the reply is blank" do
    let(:reply_body) { '' }

    it "raises an EmptyEmailError" do
      expect { receiver.execute }.to raise_error(Gitlab::Email::EmptyEmailError)
    end
  end

  context "when everything is fine" do
    before do
      setup_attachment
    end

    it "creates a comment" do
      expect { receiver.execute }.to change { noteable.notes.count }.by(1)
      new_note = noteable.notes.last

      expect(new_note.author).to eq(sent_notification.recipient)
      expect(new_note.position).to eq(note.position)
      expect(new_note.note).to include("I could not disagree more.")
      expect(new_note.in_reply_to?(note)).to be_truthy
    end

    it "adds all attachments" do
      expect_next_instance_of(Gitlab::Email::AttachmentUploader) do |uploader|
        expect(uploader).to receive(:execute).with(upload_parent: group, uploader_class: NamespaceFileUploader).and_return(
          [
            {
              url: "uploads/image.png",
              alt: "image",
              markdown: markdown
            }
          ]
        )
      end

      receiver.execute

      note = noteable.notes.last
      expect(note.note).to include(markdown)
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
end
