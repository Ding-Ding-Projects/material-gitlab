# frozen_string_literal: true

module RapidDiffsHelpers
  def diff_file(path)
    header = XPath.descendant(:header).descendant(:h2)[XPath.string.n == path]
    find(:xpath, XPath.descendant(:'diff-file')[header], match: :first)
  end

  def within_diff_file(path, &block)
    within(diff_file(path), &block)
  end

  def diff_line(text, within: nil)
    scope = within ? diff_file(within) : page
    scope.find('[data-hunk-lines]', text: text, match: :first)
  end

  def scroll_to_center(element)
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", element.native)
  end

  def select_inline_view
    switch_diff_view('hunk-lines-inline') { inline_view_option.click }
  end

  def select_parallel_view
    switch_diff_view('hunk-lines-parallel') { parallel_view_option.click }
  end

  def switch_diff_view(rendered_testid)
    open_diff_view_preferences
    yield

    page.assert_selector("[data-testid='#{rendered_testid}']")
  end

  def inline_view_option
    find('[role="option"]', text: 'Inline')
  end

  def parallel_view_option
    find('[role="option"]', text: 'Side-by-side')
  end

  def open_diff_view_preferences
    button = find("button:has(svg[data-testid='preferences-icon'])")
    return if button['aria-expanded'] == 'true'

    button.click
  end

  def close_diff_view_preferences
    button = find("button:has(svg[data-testid='preferences-icon'])")
    return unless button['aria-expanded'] == 'true'

    button.click
  end
end
