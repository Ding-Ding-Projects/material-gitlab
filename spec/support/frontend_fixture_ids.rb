# frozen_string_literal: true

RSpec.configure do |config|
  integration_generator = %r{\A(\./)?(ee/)?spec/frontend/fixtures/[^/]+_integration\.rb\z}

  config.before(:context, file_path: integration_generator) do
    @frontend_fixture_first_id = FrontendFixtureIds.first_id_for(self.class.metadata[:file_path])
    @frontend_fixture_saved_sequences = FrontendFixtureIds.reserve!(@frontend_fixture_first_id)
  end

  config.after(:context, file_path: integration_generator) do
    next unless @frontend_fixture_saved_sequences

    begin
      FrontendFixtureIds.remove_repositories(@frontend_fixture_first_id)
    rescue StandardError => e
      warn "Could not remove fixture repositories: #{e.message}"
    ensure
      FrontendFixtureIds.restore!(@frontend_fixture_saved_sequences)
    end
  end
end
