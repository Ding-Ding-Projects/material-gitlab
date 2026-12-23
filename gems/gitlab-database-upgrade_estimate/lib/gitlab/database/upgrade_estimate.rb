# frozen_string_literal: true

require "openssl"

require_relative "upgrade_estimate/version"
require_relative "upgrade_estimate/collector"
require_relative "upgrade_estimate/migration_classifier"
require_relative "upgrade_estimate/snapshot"

module Gitlab
  module Database
    module UpgradeEstimate
    end
  end
end
