# frozen_string_literal: true

module API
  module Entities
    class WikiPageBasic < Grape::Entity
      expose :format, documentation: { type: 'String', example: 'markdown' }
      expose :slug, documentation: { type: 'String', example: 'deploy' }
      expose :title, documentation: { type: 'String', example: 'deploy' }

      expose :wiki_page_meta_id,
        documentation: { type: 'Integer', format: 'int64', example: 123 } do |wiki_page, options|
        meta = options.fetch(:wiki_page_metas, {})[wiki_page.slug] || wiki_page.find_or_create_meta
        meta.id
      end
    end
  end
end
