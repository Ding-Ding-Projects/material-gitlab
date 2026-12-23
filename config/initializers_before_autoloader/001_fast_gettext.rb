# frozen_string_literal: true

require_relative '../../lib/gitlab/i18n'
require_relative '../../lib/gitlab/i18n/pluralization'
require_relative '../../lib/gitlab/i18n/translation_cache'
require_relative '../../lib/gitlab/i18n/cached_po_repository'

Gitlab::I18n.setup(domain: 'gitlab', default_locale: :en)
