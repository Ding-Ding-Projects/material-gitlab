# frozen_string_literal: true

# Rails 8.0 gets no more bug-fix releases, and 8.1.4 ships the fix.
if ActiveRecord.gem_version >= Gem::Version.new('8.1')
  warn 'Rails 8.1.4 includes https://github.com/rails/rails/pull/56664. ' \
    'Remove ActiveRecord::GitlabPatches::CompositeKeyInverse.'
  return
end

module ActiveRecord
  module GitlabPatches
    # Backport of https://github.com/rails/rails/pull/56664 to Rails 8.0.
    #
    # `matches_foreign_key?` reads `reflection.foreign_key` as a single column, so a composite
    # foreign key never matches and the inverse is not set for records loaded through an
    # association scope (`pipeline.builds.latest`). Each job then loads its pipeline again.
    module CompositeKeyInverse
      private

      def matches_foreign_key?(record)
        (foreign_key_for?(record) && record_foreign_key_matches_owner?(record)) ||
          (foreign_key_for?(owner) && owner_foreign_key_matches_record?(record))
      end

      def record_foreign_key_matches_owner?(record)
        foreign_key_values(record) == active_record_primary_key_values(owner)
      end

      def owner_foreign_key_matches_record?(record)
        foreign_key_values(owner) == association_primary_key_values(record)
      end

      def foreign_key_values(record)
        Array(reflection.foreign_key).map { |key| record.read_attribute(key) }
      end

      def active_record_primary_key_values(record)
        Array(reflection.active_record_primary_key).map { |key| record.read_attribute(key) }
      end

      def association_primary_key_values(record)
        Array(reflection.association_primary_key(record.class)).map { |key| record.read_attribute(key) }
      end
    end
  end
end

ActiveSupport.on_load(:active_record) do
  ActiveRecord::Associations::Association.prepend(ActiveRecord::GitlabPatches::CompositeKeyInverse)
end
