# frozen_string_literal: true

# The cache is process-wide, so a stub (often an `instance_double`) built in one example
# must not be returned to the next.
RSpec.configure do |config|
  config.after { Ai::DuoWorkflow::DuoWorkflowService::StubCache.reset! }
end
