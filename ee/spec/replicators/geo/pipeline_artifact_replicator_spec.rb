# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::PipelineArtifactReplicator, factory_default: :keep, feature_category: :geo_replication do
  let_it_be(:project) { create_default(:project) }
  let(:model_record) { create(:ci_pipeline_artifact, :with_coverage_report) }

  include_examples 'a blob replicator'
end
