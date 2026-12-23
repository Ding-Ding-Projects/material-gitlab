# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'active record schema ignore tables initializer', feature_category: :database do
  it 'excludes the dynamic partitions and the pg_ash schema from structure dumps' do
    expect(ActiveRecord::Tasks::DatabaseTasks.structure_dump_flags)
      .to eq(['-T', 'gitlab_partitions_dynamic.*', '-N', 'ash'])
  end
end
