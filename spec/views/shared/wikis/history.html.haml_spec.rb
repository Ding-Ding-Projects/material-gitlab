# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/wikis/history.html.haml', feature_category: :wiki do
  let_it_be(:project, freeze: false) { build_stubbed(:project) }
  let_it_be(:wiki, freeze: false) { build_stubbed(:project_wiki, project: project) }
  let_it_be(:wiki_page, freeze: false) { build_stubbed(:wiki_page, container: project) }

  before do
    assign(:wiki, wiki)
    assign(:page, wiki_page)
  end

  it 'renders the Vue mount point' do
    render

    expect(rendered).to have_css('#js-vue-wiki-history')
  end

  it 'passes the page and container to the mount point' do
    render

    mount_point = Nokogiri::HTML(rendered).at_css('#js-vue-wiki-history')

    expect(mount_point.to_h).to include(
      'data-container-id' => project.id.to_s,
      'data-container-type' => 'project',
      'data-page-slug' => wiki_page.slug,
      'data-page-path' => wiki_page_path(wiki, wiki_page),
      'data-diff-path' => wiki_page_path(wiki, wiki_page, action: :diff)
    )
  end
end
