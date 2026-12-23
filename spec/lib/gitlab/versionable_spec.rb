# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Versionable, feature_category: :team_planning do
  let_it_be(:project) { create(:project) }

  let(:options) { {} }

  # description_versions stores the versioned value in a column, which the concern must not care about.
  let(:model) do
    concern_options = options

    Class.new(ApplicationRecord) do
      self.table_name = 'issues'

      def self.name
        'VersionableIssue'
      end

      include Gitlab::Versionable

      has_versions :description, class_name: 'DescriptionVersion', foreign_key: :issue_id, inverse_of: false,
        **concern_options
    end
  end

  let(:record) { model.find(create(:issue, project: project, description: 'Original').id) }

  def update_and_record!(attributes, metadata = {})
    record.update!(attributes)
    record.record_version!(metadata)
  end

  def descriptions
    record.versions.order(:id).map(&:description)
  end

  it 'records the new value when a versioned attribute changes' do
    update_and_record!(description: 'Updated')

    expect(descriptions).to eq(['Updated'])
  end

  it 'returns the new version' do
    expect(update_and_record!(description: 'Updated')).to eq(record.versions.last)
  end

  it 'adds the version metadata' do
    deleted_at = 1.day.ago.round
    update_and_record!({ description: 'Updated' }, { deleted_at: deleted_at })

    expect(record.versions.last.deleted_at).to eq(deleted_at)
  end

  it 'calls callable metadata only when it saves a version' do
    calls = 0
    metadata = -> do
      calls += 1
      {}
    end

    update_and_record!({ title: 'New title' }, metadata)
    update_and_record!({ description: 'Updated' }, metadata)

    expect(calls).to eq(1)
  end

  it 'records nothing when no versioned attribute changes' do
    expect { update_and_record!(title: 'New title') }.not_to change { DescriptionVersion.count }
  end

  it 'records nothing when the new value is blank' do
    expect { update_and_record!(description: '') }.not_to change { DescriptionVersion.count }
  end

  context 'with seed_first_version' do
    let(:options) { { seed_first_version: true } }

    it 'records the previous value before the first version', :aggregate_failures do
      record.update_column(:updated_at, 2.days.ago)
      updated_at = record.updated_at

      update_and_record!(description: 'Updated')

      expect(descriptions).to eq(%w[Original Updated])
      expect(record.versions.order(:id).first.created_at).to be_within(1.second).of(updated_at)
    end

    it 'records only the new value once versions exist' do
      update_and_record!(description: 'Updated')
      update_and_record!(description: 'Updated again')

      expect(descriptions).to eq(['Original', 'Updated', 'Updated again'])
    end

    it 'records the previous value when the new value is blank' do
      update_and_record!(description: '')

      expect(descriptions).to eq(['Original'])
    end

    it 'does not seed a blank previous value' do
      record.update_column(:description, nil)
      update_and_record!(description: 'Updated')

      expect(descriptions).to eq(['Updated'])
    end
  end

  context 'with a condition' do
    let(:options) { { if: -> { false } } }

    it 'records nothing when the condition is false' do
      expect { update_and_record!(description: 'Updated') }.not_to change { DescriptionVersion.count }
    end
  end

  context 'with a condition that reads the record' do
    let(:options) { { if: -> { title == 'Versioned' } } }

    it 'runs the condition on the record', :aggregate_failures do
      expect { update_and_record!(description: 'Updated') }.not_to change { DescriptionVersion.count }
      expect { update_and_record!(title: 'Versioned', description: 'Again') }
        .to change { DescriptionVersion.count }.by(1)
    end
  end
end
