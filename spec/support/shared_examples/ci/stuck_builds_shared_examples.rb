# frozen_string_literal: true

RSpec.shared_examples 'job is dropped with failure reason' do |failure_reason|
  it 'changes status' do
    service.execute
    job.reload

    expect(job).to be_failed
    expect(job.failure_reason).to eq(failure_reason)
  end

  context 'when job has data integrity problem' do
    it 'drops the job and logs the reason' do
      allow(::Gitlab::Ci::Build::Status::Reason).to receive(:fabricate).and_raise(StandardError.new)

      expect(Gitlab::ErrorTracking)
        .to receive(:track_exception)
        .with(anything, a_hash_including(build_id: job.id))
        .once
        .and_call_original

      service.execute
      job.reload

      expect(job).to be_failed
      expect(job.failure_reason).to eq('data_integrity_failure')
    end
  end
end

RSpec.shared_examples 'job is canceled' do
  it 'changes status' do
    service.execute
    job.reload

    expect(job).to be_canceled
  end
end

RSpec.shared_examples 'job is canceled with failure reason' do |failure_reason|
  it 'changes status' do
    service.execute
    job.reload

    expect(job).to be_canceled
    expect(job.failure_reason).to eq failure_reason
  end
end

RSpec.shared_examples 'job is unchanged' do
  it 'does not change status' do
    expect { service.execute }.not_to change { job.reload.status }
  end
end

RSpec.shared_context 'with doom! feature flag checks' do
  def expect_doom_flag_outside_transaction
    allow(Feature).to receive(:enabled?).and_call_original
    expect(Feature).to receive(:enabled?).with(:ci_build_doom_optimistic_locking, any_args)
      .and_wrap_original do |method, *args, **kwargs|
        expect(Ci::ApplicationRecord).not_to be_inside_transaction
        expect(ApplicationRecord).not_to be_inside_transaction

        method.call(*args, **kwargs)
      end
  end
end

RSpec.shared_examples 'when invalid dooms the job bypassing validations' do
  include_context 'with doom! feature flag checks'

  it 'fails the job with a data integrity error', :aggregate_failures do
    allow_next_found_instance_of(Ci::Build) do |build|
      allow(build).to receive(:drop!).and_raise(StateMachines::InvalidTransition)
    end

    expect_doom_flag_outside_transaction
    expect(Gitlab::ErrorTracking)
      .to receive(:track_exception)
      .with(anything, a_hash_including(build_id: job.id))
      .once
      .and_call_original

    service.execute
    job.reload

    expect(job).to be_failed
    expect(job.failure_reason).to eq('data_integrity_failure')
  end
end
