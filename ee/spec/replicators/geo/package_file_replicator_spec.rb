# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::PackageFileReplicator, factory_default: :keep, feature_category: :geo_replication do
  let_it_be(:project) { create_default(:project) }
  let(:model_record) { create(:package_file, :npm) }

  include_examples 'a blob replicator'
end
