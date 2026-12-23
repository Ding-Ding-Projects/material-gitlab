# frozen_string_literal: true

class Review < ApplicationRecord
  include Participable
  include Mentionable

  belongs_to :author, class_name: 'User', inverse_of: :reviews
  belongs_to :merge_request, inverse_of: :reviews
  belongs_to :project, inverse_of: :reviews

  has_many :notes, -> { order(:id) }, inverse_of: :review

  delegate :name, to: :author, prefix: true

  participant :author

  def discussion_ids
    notes.select(:discussion_id)
  end

  # @note Loads the ids as values. As a subquery (see #discussion_ids), the
  #   planner cannot use them to pick the discussion_id index. Ordered, so
  #   that a review over the limit returns the same ids on every call.
  def distinct_discussion_ids(limit:)
    notes.reorder(:discussion_id).distinct.limit(limit).pluck(:discussion_id)
  end

  def all_references(current_user = nil, extractor: nil)
    ext = super

    notes.each do |note|
      note.all_references(current_user, extractor: ext)
    end

    ext
  end

  def user_mentions
    merge_request.user_mentions.where.not(note_id: nil)
  end
end

Review.prepend_mod
