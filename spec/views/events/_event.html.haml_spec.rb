# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'events/_event.html.haml', feature_category: :user_profile do
  let(:user) { build_stubbed(:user) }
  let(:project) { build_stubbed(:project, :public) }
  let(:issue) { build_stubbed(:issue, project: project) }
  let(:event) { build_stubbed(:event, :created, project: project, target: issue, author: user) }

  let(:page) { Capybara.string(rendered) }
  let(:event_item) { page.find('li.event-item') }

  before do
    allow(view).to receive(:current_user).and_return(user)
    allow(event).to receive(:visible_to_user?).and_return(true)
  end

  it 'renders the timestamp before the content on narrow panels and after it on wide panels', :aggregate_failures do
    render partial: 'events/event', locals: { event: event }

    children = event_item.all(:xpath, './*').pluck(:class)

    expect(children.first).to include('event-item-timestamp', '@sm/panel:gl-hidden')
    expect(children.second).to include('event-item-content')
    expect(children.last).to include('event-item-timestamp', '@max-sm/panel:gl-hidden')
  end
end
