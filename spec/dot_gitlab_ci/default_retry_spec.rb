# frozen_string_literal: true

# NOTE: Do not remove the parentheses from this require statement!
#       They are necessary so it doesn't match the regex in `scripts/run-fast-specs.sh`,
#       and make the "fast" portion of that suite run slow.
require('fast_spec_helper') # NOTE: Do not remove the parentheses from this require statement!

# The gem child pipelines include only their template, not the root config, so they retry jobs
# that a runner loses only when the template sets `retry`.
RSpec.describe 'CI default retry of the gem child pipelines', feature_category: :tooling do
  root = File.expand_path('../..', __dir__)
  gem_configs = Dir.glob('{gems,vendor/gems}/*/.gitlab-ci.yml', base: root)

  # Psych tags are process-global and the CI YAML loader may have registered `!reference`;
  # unregister it while parsing so `!reference [a, b]` loads as a plain array. The templates
  # start with a `spec:` document for their inputs, the config is the document after it.
  load_config = ->(path) do
    tag = Psych.load_tags.delete('!reference')
    YAML.load_stream(File.read(File.join(root, path))).last
  ensure
    Psych.load_tags['!reference'] = tag if tag
  end

  %w[gems/gem.gitlab-ci.yml gems/gem-pg.gitlab-ci.yml].each do |template|
    it "#{template} uses .default-retry for every job", :aggregate_failures do
      config = load_config.call(template)

      expect(config['include']).to include({ 'local' => '.gitlab/ci/default-retry.yml' })
      expect(config.dig('default', 'retry')).to eq(['.default-retry', 'retry'])
    end
  end

  it 'is not replaced by a gem' do
    offenders = gem_configs.flat_map do |path|
      load_config.call(path).filter_map do |name, job|
        "#{path}: #{name}" if job.is_a?(Hash) && (job.key?('retry') || job['inherit'])
      end
    end

    expect(gem_configs).not_to be_empty
    expect(offenders).to be_empty, "These jobs do not use the default retry: #{offenders.join(', ')}"
  end
end
