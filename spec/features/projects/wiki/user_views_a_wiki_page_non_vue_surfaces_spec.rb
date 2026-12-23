# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project wiki > User views a wiki page non-Vue surfaces', feature_category: :wiki do
  let_it_be(:user) { create(:user) }

  let(:wiki) { create(:project_wiki, user: user, project: project) }
  let(:project) { create(:project, namespace: user.namespace, creator: user) }

  let(:wiki_page) do
    create(:wiki_page, wiki: wiki, title: 'home', content: 'home content')
  end

  before do
    sign_in(user)
  end

  context 'when page has invalid content encoding' do
    let(:content) { (+'whatever').force_encoding('ISO-8859-1') }

    before do
      allow(Gitlab::EncodingHelper).to receive(:encode!).and_return(content)

      visit(wiki_page_path(wiki, wiki_page))
    end

    it 'shows error' do
      page.within(:css, '.flash-notice') do
        expect(page).to have_text(
          'The content of this page is not encoded in UTF-8. Edits can only be made via the Git repository.'
        )
      end
    end
  end
end
