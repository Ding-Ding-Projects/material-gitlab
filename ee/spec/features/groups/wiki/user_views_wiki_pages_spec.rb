# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group wiki > User views wiki pages', :js, feature_category: :wiki do
  include WikiHelpers

  let_it_be(:user) { create(:user) }

  let(:group) { create(:group) }
  let(:wiki) { create(:group_wiki, user: user, group: group) }

  let!(:wiki_page1) do
    create(:wiki_page, wiki: wiki, title: '3 home', content: '3')
  end

  let!(:wiki_page2) do
    create(:wiki_page, wiki: wiki, title: '1 home', content: '1')
  end

  let!(:wiki_page3) do
    create(:wiki_page, wiki: wiki, title: '2 home', content: '2')
  end

  before do
    stub_group_wikis(true)
    wiki.container.add_owner(user)
    sign_in(user)
  end

  context 'with the Vue pages list' do
    let(:page_titles) { ['1 home', '2 home', '3 home'] }

    def listed_page_titles
      within_testid('wiki-pages-list') do
        expect(page).to have_testid('wiki-page-link', count: page_titles.size)

        all_by_testid('wiki-page-link').map(&:text)
      end
    end

    before do
      visit(wiki_path(wiki, action: :pages))
    end

    it 'shows the heading and a link to create a new page' do
      expect(page).to have_testid('page-heading', text: 'Wiki pages')
      expect(page).to have_link('New page')
    end

    it 'lists the pages in ascending order' do
      expect(listed_page_titles).to eq(page_titles)
    end

    it 'links each page to the page' do
      within_testid('wiki-pages-list') do
        expect(page).to have_link('1 home', href: wiki_page_path(wiki, wiki_page2))
      end
    end

    context 'when the sort direction is reversed' do
      before do
        find_by_testid('wiki-pages-sort-button').click
      end

      it 'lists the pages in descending order without reloading the page' do
        expect(page).to have_current_path(wiki_path(wiki, action: :pages, direction: 'desc'))
        within_testid('wiki-pages-list') do
          expect(page).to have_text(/#{page_titles.reverse.join('.*')}/m)
        end
        expect(listed_page_titles).to eq(page_titles.reverse)
      end
    end
  end

  it_behaves_like 'Wiki redirection'
end
