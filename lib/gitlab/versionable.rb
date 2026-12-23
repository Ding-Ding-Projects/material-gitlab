# frozen_string_literal: true

module Gitlab
  # Keeps an edit history: after a save that changes a versioned attribute to a present value, `record_version!`
  # records the new values in a version record. The version model decides where the values live (a column or
  # external storage).
  module Versionable
    extend ActiveSupport::Concern

    included do
      class_attribute :versioned_attributes, instance_writer: false, default: [].freeze
      class_attribute :seed_first_version, instance_writer: false, default: false
      class_attribute :versioning_condition, instance_writer: false
      class_attribute :current_version_foreign_key, instance_writer: false
    end

    class_methods do
      # rubocop:disable Naming/PredicatePrefix, Rails/ReflectionClassName -- an association macro, like has_many
      def has_versions(
        *attributes, class_name:, foreign_key:, inverse_of:, seed_first_version: false,
        current_version_foreign_key: nil, **options)
        options.assert_valid_keys(:if)
        self.versioned_attributes = attributes.map(&:to_s).freeze
        self.seed_first_version = seed_first_version
        self.versioning_condition = options[:if]

        has_many :versions, class_name: class_name, foreign_key: foreign_key, inverse_of: inverse_of

        return unless current_version_foreign_key

        self.current_version_foreign_key = current_version_foreign_key
        belongs_to :current_version, class_name: class_name, foreign_key: current_version_foreign_key,
          optional: true, inverse_of: false
      end
      # rubocop:enable Naming/PredicatePrefix, Rails/ReflectionClassName
    end

    # @note Call it after the save and in the same transaction, so the record and its version commit together.
    def record_version!(metadata = {})
      return unless saved_change_to_versioned_attributes?

      version = create_version(metadata) if versioning_allowed?
      update_current_version(version)
      version
    end

    private

    def versioning_allowed?
      versioning_condition.nil? || instance_exec(&versioning_condition)
    end

    def create_version(metadata)
      create_seed_version if seed_first_version && !versions.exists?

      values = versioned_attributes.index_with { |attribute| read_attribute(attribute) }
      return if values.values.all?(&:blank?)

      versions.create!(values.merge(resolve_version_metadata(metadata)))
    end

    # @note With no new version, no version holds the new values, also when the condition skipped versioning.
    def update_current_version(version)
      return unless current_version_foreign_key
      return if self[current_version_foreign_key] == version&.id

      update_column(current_version_foreign_key, version&.id)
    end

    def saved_change_to_versioned_attributes?
      versioned_attributes.any? { |attribute| saved_change_to_attribute?(attribute) }
    end

    def resolve_version_metadata(metadata)
      (metadata.respond_to?(:call) ? metadata.call : metadata) || {}
    end

    # @note A record that existed before versioning has no version of its earlier values. No column records when
    #   they were written, so the seed takes the last `updated_at`, the latest time they can date from.
    def create_seed_version
      values = versioned_attributes.index_with { |attribute| attribute_before_last_save(attribute) }
      return if values.values.all?(&:blank?)

      versions.create!(values.merge(created_at: attribute_before_last_save(:updated_at) || created_at))
    end
  end
end
