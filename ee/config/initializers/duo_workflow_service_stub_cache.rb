# frozen_string_literal: true

# A forked worker must not reuse a gRPC channel created in its parent process.
Gitlab::Cluster::LifecycleEvents.on_worker_start do
  Ai::DuoWorkflow::DuoWorkflowService::StubCache.reset!
end
