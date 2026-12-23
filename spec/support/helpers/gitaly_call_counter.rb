# frozen_string_literal: true

module GitalyCallCounter
  # @note Gitaly's own counter lives in the request store, which is cleared when each request ends.
  def count_gitaly_calls
    calls = 0
    allow(Gitlab::GitalyClient).to receive(:call).and_wrap_original do |original, *args, **kwargs, &block|
      calls += 1
      original.call(*args, **kwargs, &block)
    end

    yield
    calls
  end
end
