# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SystemCheck::App::HashedStorageAllProjectsCheck, :silence_stdout do
  subject(:check) { described_class.new }

  describe '#check?' do
    it 'fails when at least one project is in legacy storage' do
      create(:project, :legacy_storage)

      expect(check.check?).to be_falsey
    end

    it 'succeeds when all projects are in hashed storage' do
      create(:project)

      expect(check.check?).to be_truthy
    end
  end
end
