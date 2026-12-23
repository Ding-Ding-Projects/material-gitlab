# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Mcp::IdTypeArgument, feature_category: :mcp_server do
  describe '.normalize!' do
    let(:properties) do
      {
        project_id: { type: 'string' },
        group_id: { type: 'string' },
        milestone_id: { type: 'string' },
        merge_request_iid: { type: 'integer' },
        pipeline_id: { type: 'integer' },
        todo_id: { type: 'integer' },
        id: { type: 'string' }
      }
    end

    let(:tool) do
      instance_double(Mcp::Tools::Base::BaseService,
        input_schema: { type: 'object', properties: properties })
    end

    def normalize(arguments)
      described_class.normalize!(tool, arguments)
    end

    it 'returns no rewrites when arguments cannot be iterated as pairs' do
      expect(described_class.normalize!(tool, nil)).to eq([])
    end

    it 'returns no rewrites when no ID argument is present' do
      arguments = { 'title' => 'Keep' }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('title' => 'Keep')
    end

    it 'returns no rewrites when the schema has no properties' do
      allow(tool).to receive(:input_schema).and_return({ type: 'object' })
      arguments = { 'project_id' => 42 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('project_id' => 42)
    end

    it 'coerces a positive integer project_id and group_id to strings' do
      arguments = { 'project_id' => 42, 'group_id' => 7 }

      expect(normalize(arguments)).to contain_exactly('project_id:integer->string', 'group_id:integer->string')
      expect(arguments).to eq('project_id' => '42', 'group_id' => '7')
    end

    it 'coerces a positive integer for a digit-accepting string milestone_id' do
      arguments = { 'milestone_id' => 9 }

      expect(normalize(arguments)).to eq(['milestone_id:integer->string'])
      expect(arguments).to eq('milestone_id' => '9')
    end

    it 'coerces a positive integer id when the schema types id as a string' do
      arguments = { 'id' => 15 }

      expect(normalize(arguments)).to eq(['id:integer->string'])
      expect(arguments).to eq('id' => '15')
    end

    it 'leaves a zero, negative, boolean, or float string-typed ID unchanged' do
      [
        { 'project_id' => 0 },
        { 'project_id' => -1 },
        { 'project_id' => true },
        { 'project_id' => 1.5 }
      ].each do |arguments|
        original = arguments.dup

        expect(normalize(arguments)).to eq([])
        expect(arguments).to eq(original)
      end
    end

    it 'does not coerce a string-typed ID whose schema has an enum' do
      properties[:milestone_wildcard_id] = { type: 'string', enum: %w[NONE ANY] }
      arguments = { 'milestone_wildcard_id' => 1 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('milestone_wildcard_id' => 1)
    end

    it 'coerces a string-typed ID when the enum includes the digit string' do
      properties[:custom_id] = { type: 'string', enum: %w[1 2] }
      arguments = { 'custom_id' => 1 }

      expect(normalize(arguments)).to eq(['custom_id:integer->string'])
      expect(arguments).to eq('custom_id' => '1')
    end

    it 'does not coerce a string-typed ID whose pattern rejects digits' do
      properties[:profile_id] = { type: 'string', pattern: '^gid://' }
      arguments = { 'profile_id' => 42 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('profile_id' => 42)
    end

    it 'coerces a string-typed ID whose pattern accepts digits' do
      properties[:numeric_id] = { type: 'string', pattern: '^\\d+$' }
      arguments = { 'numeric_id' => 42 }

      expect(normalize(arguments)).to eq(['numeric_id:integer->string'])
      expect(arguments).to eq('numeric_id' => '42')
    end

    it 'coerces a digits-only string for *_iid and integer-typed *_id fields' do
      arguments = { 'merge_request_iid' => '3', 'pipeline_id' => '18', 'todo_id' => '5' }

      expect(normalize(arguments)).to contain_exactly(
        'merge_request_iid:string->integer',
        'pipeline_id:string->integer',
        'todo_id:string->integer'
      )
      expect(arguments).to eq('merge_request_iid' => 3, 'pipeline_id' => 18, 'todo_id' => 5)
    end

    it 'leaves zero, non-digit, signed, blank, or padded integer-typed IDs unchanged' do
      [
        { 'todo_id' => '0' },
        { 'todo_id' => '00' },
        { 'merge_request_iid' => '12a' },
        { 'merge_request_iid' => '-1' },
        { 'merge_request_iid' => '' },
        { 'merge_request_iid' => ' 3' },
        { 'merge_request_iid' => '3 ' }
      ].each do |arguments|
        original = arguments.dup

        expect(normalize(arguments)).to eq([])
        expect(arguments).to eq(original)
      end
    end

    it 'does not coerce a digits-only string for a string-typed ID' do
      arguments = { 'project_id' => '42' }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('project_id' => '42')
    end

    it 'leaves an integer-typed ID that is already an integer unchanged' do
      arguments = { 'merge_request_iid' => 3 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('merge_request_iid' => 3)
    end

    it 'does not coerce fields whose schema type is not a single string or integer' do
      properties[:vulnerability_id] = {
        anyOf: [{ type: 'integer', minimum: 1 }, { type: 'string', pattern: '^\\d+$' }]
      }
      arguments = { 'vulnerability_id' => 567 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('vulnerability_id' => 567)
    end

    it 'does not coerce array ID fields or nested objects' do
      properties[:assignee_ids] = { type: 'array', items: { type: 'integer' } }
      properties[:actions] = {
        type: 'array',
        items: { type: 'object', properties: { last_commit_id: { type: 'string' } } }
      }
      arguments = { 'assignee_ids' => [1], 'actions' => [{ 'last_commit_id' => 99 }] }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('assignee_ids' => [1], 'actions' => [{ 'last_commit_id' => 99 }])
    end

    it 'coerces IDs when the schema uses string keys' do
      allow(tool).to receive(:input_schema).and_return(
        'type' => 'object',
        'properties' => { 'project_id' => { 'type' => 'string' }, 'merge_request_iid' => { 'type' => 'integer' } }
      )
      arguments = { 'project_id' => 42, 'merge_request_iid' => '3' }

      expect(normalize(arguments)).to contain_exactly('project_id:integer->string', 'merge_request_iid:string->integer')
      expect(arguments).to eq('project_id' => '42', 'merge_request_iid' => 3)
    end

    it 'does not coerce an ID argument missing from the schema' do
      arguments = { 'unknown_id' => 4 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('unknown_id' => 4)
    end

    it 'does not coerce a schema property that is not a hash' do
      properties[:broken_id] = 'string'
      arguments = { 'broken_id' => 4 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('broken_id' => 4)
    end

    it 'does not coerce a non-ID field even when the value type mismatches' do
      properties[:title] = { type: 'string' }
      arguments = { 'project_id' => 'gitlab-org/gitlab', 'title' => 12 }

      expect(normalize(arguments)).to eq([])
      expect(arguments).to eq('project_id' => 'gitlab-org/gitlab', 'title' => 12)
    end
  end

  describe 'registered tools' do
    it 'coerces mismatched ID types declared by each tool schema' do
      Mcp::Tools::Manager.new.tools.each_value do |tool|
        properties = tool.input_schema.to_h.with_indifferent_access[:properties]
        next if properties.nil?

        properties.each do |key, property|
          next unless key.to_s.match?(described_class::ID_KEY)
          next unless property.is_a?(Hash)

          type = property[:type]
          if type == 'string' && property[:enum].nil? && property[:pattern].nil?
            arguments = { key.to_s => 4 }
            expect(described_class.normalize!(tool, arguments)).to eq(["#{key}:integer->string"])
            expect(arguments[key.to_s]).to eq('4')
          elsif type == 'integer'
            arguments = { key.to_s => '4' }
            expect(described_class.normalize!(tool, arguments)).to eq(["#{key}:string->integer"])
            expect(arguments[key.to_s]).to eq(4)
          end
        end
      end
    end
  end
end
