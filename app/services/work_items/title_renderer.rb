# frozen_string_literal: true

module WorkItems
  # Renders work item titles in one pass and stores the result on +redacted_title_html+,
  # byte-for-byte the same as +MarkupHelper.markdown_field+ for a single work item.
  # Mirrors WorkItems::DescriptionRenderer.
  class TitleRenderer
    def initialize(user:)
      @user = user
    end

    def render(work_items)
      pending = Array(work_items).reject(&:redacted_title_html)
      return if pending.empty?

      # Same options as DescriptionRenderer, so list and detail HTML stay identical.
      Banzai::ObjectRenderer
        .new(user: @user, redaction_context: { only_path: true })
        .render(pending, :title)

      pending.each do |work_item|
        work_item.redacted_title_html = Hamlit::RailsHelpers.preserve(work_item.redacted_title_html)
      end
    end
  end
end
