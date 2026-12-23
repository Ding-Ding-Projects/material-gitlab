# frozen_string_literal: true

require 'fast_spec_helper'
require 'open3'
require 'tmpdir'

RSpec.describe 'tooling/bin/lefthook_with_lock', feature_category: :tooling do
  let(:script) { File.expand_path('../../../../../tooling/bin/lefthook_with_lock', __dir__) }
  let(:root) { File.realpath(Dir.mktmpdir) }
  let(:repo) { File.join(root, 'main') }
  let(:worktree) { File.join(root, 'linked') }
  let(:lock_dir) { File.join(repo, '.git', 'lefthook-danger.lock') }
  let(:log) { File.join(root, 'log') }
  let(:release_file) { File.join(root, 'release') }
  let(:spawned_pids) { [] }

  let(:git_env) do
    {
      'GIT_CONFIG_GLOBAL' => '/dev/null', 'GIT_CONFIG_SYSTEM' => '/dev/null',
      'GIT_AUTHOR_NAME' => 'Test', 'GIT_AUTHOR_EMAIL' => 'test@example.com',
      'GIT_COMMITTER_NAME' => 'Test', 'GIT_COMMITTER_EMAIL' => 'test@example.com'
    }
  end

  before do
    FileUtils.mkdir_p(repo)
    git(repo, 'init', '-q', '-b', 'master')
    git(repo, 'commit', '-q', '--allow-empty', '-m', 'base')
    git(repo, 'worktree', 'add', '-q', '-b', 'other', worktree)
  end

  after do
    FileUtils.touch(release_file)
    stop_spawned_scripts
    FileUtils.rm_rf(root)
  end

  def git(dir, *args)
    _stdout, stderr, status = Open3.capture3(git_env, 'git', '-C', dir, *args)
    raise "git #{args.join(' ')} failed: #{stderr}" unless status.success?
  end

  def run_script(dir, *command, env: {})
    Open3.capture3(env, script, 'danger', *command, chdir: dir)
  end

  def spawn_script(dir, *command, env: {}, err: File::NULL)
    pid = Process.spawn(env, script, 'danger', *command, chdir: dir, out: File::NULL, err: err)
    spawned_pids << pid
    pid
  end

  def stop_spawned_scripts
    spawned_pids.each do |pid|
      next if Process.wait(pid, Process::WNOHANG)

      Process.kill('TERM', pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    end
  end

  def wait_until(timeout: 10)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until yield
      raise 'Timed out waiting for condition' if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.05
    end
  end

  it 'runs the command and returns its output and zero status', :aggregate_failures do
    stdout, _stderr, status = run_script(repo, 'echo', 'hello')

    expect(stdout).to eq("hello\n")
    expect(status).to be_success
  end

  it 'returns the exit status of a failing command' do
    _stdout, _stderr, status = run_script(repo, 'sh', '-c', 'exit 3')

    expect(status.exitstatus).to eq(3)
  end

  it 'removes the lock afterwards, also when the command fails', :aggregate_failures do
    run_script(repo, 'true')
    expect(File).not_to exist(lock_dir)

    run_script(repo, 'false')
    expect(File).not_to exist(lock_dir)
  end

  it 'holds the lock in the common git dir, also from a linked worktree', :aggregate_failures do
    command = ['sh', '-c', "pwd > #{File.join(root, 'cwd')}; test -d '#{lock_dir}'"]

    _stdout, _stderr, status = run_script(worktree, *command)

    expect(File.read(File.join(root, 'cwd')).chomp).to eq(File.realpath(worktree))
    expect(status).to be_success
  end

  it 'does not run commands from two worktrees at the same time', :aggregate_failures do
    first = spawn_script(repo, 'sh', '-c',
      "echo first-start >> #{log}; while [ ! -e #{release_file} ]; do sleep 0.05; done; echo first-end >> #{log}")
    wait_until { File.exist?(log) }

    second = spawn_script(worktree, 'sh', '-c', "echo second-start >> #{log}")
    sleep 1
    expect(File.read(log)).to eq("first-start\n")

    FileUtils.touch(release_file)
    Process.wait(first)
    Process.wait(second)

    expect(File.read(log).split("\n")).to eq(%w[first-start first-end second-start])
    expect(File).not_to exist(lock_dir)
  end

  it 'removes the lock and stops the command on SIGTERM', :aggregate_failures do
    started = File.join(root, 'started')
    pid = spawn_script(repo, 'sh', '-c', "touch #{started}; exec sleep 60")
    wait_until { File.exist?(started) }

    Process.kill('TERM', pid)
    _pid, status = Process.wait2(pid)

    expect(status.exitstatus).to eq(143)
    expect(File).not_to exist(lock_dir)
  end

  it 'takes over a lock whose holder is dead', :aggregate_failures do
    dead_pid = Process.spawn('true').tap { |pid| Process.wait(pid) }
    FileUtils.mkdir_p(lock_dir)
    File.write(File.join(lock_dir, 'pid'), dead_pid.to_s)

    stdout, _stderr, status = run_script(worktree, 'echo', 'ran', env: { 'LEFTHOOK_LOCK_TIMEOUT' => '5' })

    expect(stdout).to eq("ran\n")
    expect(status).to be_success
    expect(File).not_to exist(lock_dir)
  end

  it 'fails without running the command when a live holder keeps the lock past the timeout', :aggregate_failures do
    FileUtils.mkdir_p(lock_dir)
    File.write(File.join(lock_dir, 'pid'), Process.pid.to_s)
    File.write(File.join(lock_dir, 'worktree'), repo)

    stdout, stderr, status = run_script(worktree, 'echo', 'ran', env: { 'LEFTHOOK_LOCK_TIMEOUT' => '1' })

    expect(stdout).to be_empty
    expect(status.exitstatus).to eq(1)
    expect(stderr).to include('Timed out after 1s', lock_dir, "pid #{Process.pid}", repo)
    expect(File).to exist(lock_dir)
  end

  it 'honours the timeout when a stale lock cannot be removed', :aggregate_failures do
    FileUtils.mkdir_p(lock_dir)
    # Above any kernel pid_max, so the holder is dead and its pid cannot be reused while the wrapper loops.
    File.write(File.join(lock_dir, 'pid'), '99999999')
    bin = File.join(root, 'bin')
    FileUtils.mkdir_p(bin)
    File.write(File.join(bin, 'rm'), "#!/bin/sh\nexit 1\n")
    FileUtils.chmod(0o755, File.join(bin, 'rm'))

    err_file = File.join(root, 'err')
    pid = spawn_script(
      worktree, 'echo', 'ran',
      env: { 'PATH' => "#{bin}:#{ENV['PATH']}", 'LEFTHOOK_LOCK_TIMEOUT' => '1' }, err: err_file
    )
    status = nil
    wait_until { (_pid, status = Process.wait2(pid, Process::WNOHANG)) && status }

    expect(status.exitstatus).to eq(1)
    expect(File.read(err_file)).to include('Timed out after 1s', "#{lock_dir}.takeover")
  end

  it 'finds the lock directory when CDPATH contains the current directory', :aggregate_failures do
    stdout, _stderr, status = run_script(repo, 'echo', 'ran', env: { 'CDPATH' => '.', 'LEFTHOOK_LOCK_TIMEOUT' => '2' })

    expect(stdout).to eq("ran\n")
    expect(status).to be_success
  end

  it 'prints usage and fails without a command', :aggregate_failures do
    _stdout, stderr, status = Open3.capture3(script, 'danger', chdir: repo)

    expect(status.exitstatus).to eq(2)
    expect(stderr).to include('Usage')
  end
end
