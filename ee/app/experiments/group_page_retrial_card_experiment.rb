# frozen_string_literal: true

class GroupPageRetrialCardExperiment < ApplicationExperiment
  def self.context_keys
    %i[namespace]
  end

  control { nil }
  candidate { nil }
end
