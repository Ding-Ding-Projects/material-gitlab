# frozen_string_literal: true

require 'fast_spec_helper'
require 'labkit/context'
require 'gitlab/safe_request_store'

class LoggerA < Gitlab::Logger
  def self.file_name_noext
    'loggerA'
  end
end

class LoggerB < Gitlab::JsonLogger
  def self.file_name_noext
    'loggerB'
  end
end

class TestLogger < Gitlab::MultiDestinationLogger
  LOGGERS = [LoggerA, LoggerB].freeze

  def self.loggers
    LOGGERS
  end
end

class EmptyLogger < Gitlab::MultiDestinationLogger
  def self.loggers
    []
  end
end

RSpec.describe Gitlab::MultiDestinationLogger, feature_category: :scalability do
  after(:all) do
    TestLogger.loggers.each do |logger|
      log_file_path = Rails.root.join('log', logger.file_name).to_s
      File.delete(log_file_path)
    end
  end

  context 'with no primary logger set' do
    subject(:logger) { EmptyLogger }

    it 'primary_logger raises an error' do
      expect { logger.primary_logger }.to raise_error(NotImplementedError)
    end
  end

  context 'with 2 loggers set' do
    subject(:logger) { TestLogger }

    it 'logs info to 2 loggers' do
      expect(logger.loggers).to all(receive(:build).and_call_original)

      logger.info('Hello World')
    end

    describe '#add' do
      it 'passes the method to loggers' do
        expect_next_instance_of(LoggerA) do |instance|
          expect(instance).to receive(:add).and_call_original
        end
        expect_next_instance_of(LoggerB) do |instance|
          expect(instance).to receive(:add).and_call_original
        end

        logger.add(::Logger::INFO) { 'Hello!' }
      end
    end
  end
end
