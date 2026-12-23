import { editor as monacoEditor } from 'monaco-editor';
import { setDiagnosticsOptions } from 'monaco-yaml';
import { http, HttpResponse } from 'msw';
import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { CONTENT_UPDATE_DEBOUNCE } from '~/editor/constants';
import policySchema from '../../../../../app/validators/json_schemas/security_orchestration_policy.json';
import {
  findButtonContainingText,
  waitAndClick,
  waitForAssertion,
} from '../test_support/dom_helpers';
import { server } from '../test_support/harness';
// Loads the lazily imported editor and its Monaco graph at file load. Transforming it inside
// the test blocks the event loop past the test timeout on a cold CI runner.
import 'ee/security_orchestration/components/yaml_editor.vue';
import updatePolicy from '../fixture_variants/update_policy';
import { GROUP_PATH, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

// jsdom has no web worker for monaco-yaml's language service, and Jest mocks the package,
// so these specs assert what the editor hands the language service, not the markers it draws.

const SCHEMA_PATH = /\/-\/security\/policies\/schema$/;

const findSaveButton = () => document.querySelector('[data-testid="save-policy"]');
const findErrorAlert = () => document.querySelector('[data-testid="error-alert"]');

let schemaRequests;
const recordSchemaRequest = ({ request }) => {
  if (SCHEMA_PATH.test(new URL(request.url).pathname)) schemaRequests.push(request.url);
};

// Waits for the instance this example creates: models left by an earlier example would
// satisfy a wait on `monacoEditor.getModels()` before this editor exists.
const bootYamlMode = async ({ fullPath, policyType }) => {
  let editorInstance;
  const created = monacoEditor.onDidCreateEditor((instance) => {
    editorInstance = instance;
  });

  mountPolicyEditor({ policy: null, policyType, fullPath });

  // `findButtonByText` computes styles on every poll, which the larger group editor
  // pushes past the slow-wait ceiling.
  await waitAndClick(() => findButtonContainingText('.yaml mode', document.body));
  await waitForAssertion(() => {
    expect(editorInstance?.getModel() ?? null).not.toBe(null);
  });
  created.dispose();

  return editorInstance;
};

describe('Security policy editor YAML schema', () => {
  beforeEach(() => {
    schemaRequests = [];
    server.events.on('request:start', recordSchemaRequest);
  });

  afterEach(() => {
    server.events.removeListener('request:start', recordSchemaRequest);
  });

  describe.each`
    fullPath        | policyType                 | schemaPath
    ${PROJECT_PATH} | ${'scan_execution_policy'} | ${'/flightjs/Flight/-/security/policies/schema'}
    ${GROUP_PATH}   | ${'approval_policy'}       | ${'/groups/flightjs/-/security/policies/schema'}
  `('for $policyType at $fullPath', ({ fullPath, policyType, schemaPath }) => {
    let editorInstance;

    setupBeforeEach(async () => {
      editorInstance = await bootYamlMode({ fullPath, policyType });

      // Registration follows the schema fetch the editor starts once it is ready.
      await waitForAssertion(() => {
        expect(setDiagnosticsOptions).toHaveBeenCalled();
      });
    });

    // One example per boot: each boot loads Monaco, and the four checks share it.
    it('requests its namespace schema and registers it, validating, for the editor file', () => {
      expect(schemaRequests.map((url) => new URL(url).pathname)).toEqual([schemaPath]);

      const [{ validate, schemas }] = setDiagnosticsOptions.mock.calls.at(-1);
      const modelFileName = editorInstance.getModel().uri.path.split('/').pop();

      expect(validate).toBe(true);
      expect(schemas).toHaveLength(1);

      const [{ uri, fileMatch, schema }] = schemas;

      expect(uri).toBe(schemaRequests[0]);
      expect(fileMatch).toEqual([modelFileName]);
      expect(schema.properties.type.enum).toBe(policyType);
      expect(schema.properties[policyType]).toEqual(policySchema.properties[policyType]);

      expect(editorInstance.getRawOptions().readOnly).toBe(false);
      expect(findErrorAlert()).toBe(null);
    });
  });

  describe('when the schema request fails', () => {
    const BODY = `name: Policy typed without a schema
description: ''
enabled: true
rules:
  - type: any_merge_request
    branch_type: protected
    commits: any
actions:
  - type: require_approval
    approvals_required: 1
    role_approvers:
      - owner
`;
    const TYPED_YAML = `type: approval_policy\n${BODY}`;
    // The editor re-serialises the buffer on save, which moves `type` last.
    const SUBMITTED_YAML = `${BODY}type: approval_policy\n`;

    let editorInstance;

    setupBeforeEach(async () => {
      // Stubbed to fail so the flow stops at the save mutation.
      setQueryVariant(updatePolicy).error();

      const failed = new Promise((resolve) => {
        server.use(
          http.get(SCHEMA_PATH, () => {
            resolve();
            return new HttpResponse(null, { status: 500 });
          }),
        );
      });

      editorInstance = await bootYamlMode({
        fullPath: PROJECT_PATH,
        policyType: 'approval_policy',
      });
      await failed;
      // One macrotask for the editor to handle the failed response.
      await new Promise((resolve) => {
        setTimeout(resolve);
      });
    });

    it('keeps YAML mode usable, so the user can type a policy and save it', async () => {
      expect(editorInstance.getRawOptions().readOnly).toBe(false);
      expect(findErrorAlert()).toBe(null);

      editorInstance.getModel().setValue(TYPED_YAML);

      // source_editor.vue debounces its `input` by this much before the buffer reaches the page.
      await new Promise((resolve) => {
        setTimeout(resolve, CONTENT_UPDATE_DEBOUNCE * 2);
      });

      expect(findErrorAlert()).toBe(null);

      findSaveButton().click();

      await waitForAssertion(() => {
        expect(lastRequestVariables('updatePolicy')).toEqual({
          mode: 'APPEND',
          name: 'Policy typed without a schema',
          fullPath: PROJECT_PATH,
          policyYaml: SUBMITTED_YAML,
        });
      });
    });
  });
});
