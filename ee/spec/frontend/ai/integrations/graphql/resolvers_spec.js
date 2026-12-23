import { CLAUDE_INTEGRATION_STORAGE_KEY, resolvers } from 'ee/ai/integrations/graphql/resolvers';

describe('AI integrations resolvers', () => {
  const resolve = (fullPath) => resolvers.Query.claudeIntegration(null, { fullPath });
  const store = (value) => localStorage.setItem(CLAUDE_INTEGRATION_STORAGE_KEY, value);
  const stored = () => JSON.parse(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY));

  afterEach(() => {
    localStorage.clear();
  });

  describe('claudeIntegration', () => {
    describe('with nothing stored', () => {
      it('is not enabled', () => {
        expect(resolve('my-group')).toEqual({
          __typename: 'ClaudeIntegration',
          id: 'my-group',
          enabled: false,
          boundary: 'ALL',
        });
      });
    });

    describe('with a group stored as enabled', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'my-group': { enabled: true } }));
      });

      it('is enabled for that group', () => {
        expect(resolve('my-group').enabled).toBe(true);
      });

      it('is not enabled for another group', () => {
        expect(resolve('other-group').enabled).toBe(false);
      });
    });

    describe.each([
      'not json',
      'null',
      '{"my-group":{"enabled":"false"}}',
      '{"my-group":{"enabled":"true"}}',
      '{"my-group":{"enabled":1}}',
      '{"my-group":null}',
      '{"my-group":"enabled"}',
      '[]',
      '"my-group"',
      '7',
    ])('with the stored value %s', (value) => {
      beforeEach(() => {
        store(value);
      });

      it('is not enabled', () => {
        expect(resolve('my-group').enabled).toBe(false);
      });

      it('falls back to all groups and projects', () => {
        expect(resolve('my-group').boundary).toBe('ALL');
      });
    });

    describe('with a boundary stored for a group', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'my-group': { enabled: true, boundary: 'ALLOW' } }));
      });

      it('returns it for that group', () => {
        expect(resolve('my-group').boundary).toBe('ALLOW');
      });

      it('returns all groups and projects for another group', () => {
        expect(resolve('other-group').boundary).toBe('ALL');
      });
    });

    describe.each([null, 7, { groups: [] }])('with the boundary stored as %j', (boundary) => {
      beforeEach(() => {
        store(JSON.stringify({ 'my-group': { enabled: true, boundary } }));
      });

      it('returns no boundary', () => {
        expect(resolve('my-group').boundary).toBeNull();
      });
    });
  });

  describe('claudeIntegrationEnable', () => {
    const enable = (groupPath, boundary) =>
      resolvers.Mutation.claudeIntegrationEnable(null, { groupPath, boundary });

    describe.each(['ALL', 'ALLOW', 'DENY'])('with the boundary %s', (boundary) => {
      it('stores the group as enabled with that boundary', () => {
        enable('my-group', boundary);

        expect(stored()).toEqual({ 'my-group': { enabled: true, boundary } });
      });

      it('answers with the integration and no errors', () => {
        expect(enable('my-group', boundary)).toEqual({
          __typename: 'ClaudeIntegrationEnablePayload',
          claudeIntegration: {
            __typename: 'ClaudeIntegration',
            id: 'my-group',
            enabled: true,
            boundary,
          },
          errors: [],
        });
      });

      it('is read back as enabled with that boundary', () => {
        enable('my-group', boundary);

        expect(resolve('my-group')).toMatchObject({ enabled: true, boundary });
      });
    });

    describe.each(['EVERYTHING', '', null, 7, undefined, 'toString'])(
      'with the unknown boundary %j',
      (boundary) => {
        it('answers with an error and no integration', () => {
          expect(enable('my-group', boundary)).toEqual({
            __typename: 'ClaudeIntegrationEnablePayload',
            claudeIntegration: null,
            errors: ['boundary_not_included'],
          });
        });

        it('stores nothing', () => {
          enable('my-group', boundary);

          expect(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY)).toBeNull();
        });
      },
    );

    describe('when another group is stored', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'other-group': { enabled: true, boundary: 'DENY' } }));
      });

      it('keeps it', () => {
        enable('my-group', 'ALL');

        expect(stored()).toEqual({
          'other-group': { enabled: true, boundary: 'DENY' },
          'my-group': { enabled: true, boundary: 'ALL' },
        });
      });
    });

    describe('when the group is already enabled', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'my-group': { enabled: true, boundary: 'DENY' } }));
      });

      it('replaces its boundary', () => {
        enable('my-group', 'ALL');

        expect(stored()).toEqual({ 'my-group': { enabled: true, boundary: 'ALL' } });
      });
    });

    describe.each(['not json', 'null', '[]', '["a"]', '"text"', '7'])(
      'when the stored value is %s',
      (value) => {
        beforeEach(() => {
          store(value);
        });

        it('replaces it with only this group', () => {
          enable('my-group', 'ALL');

          expect(stored()).toEqual({ 'my-group': { enabled: true, boundary: 'ALL' } });
        });
      },
    );

    describe.each(['constructor', 'toString', '__proto__', 'my-group/subgroup'])(
      'for a group named %s',
      (groupPath) => {
        beforeEach(() => {
          store(JSON.stringify({ 'my-group': { enabled: true, boundary: 'DENY' } }));
          enable(groupPath, 'ALL');
        });

        it('is read back as enabled', () => {
          expect(resolve(groupPath).enabled).toBe(true);
        });

        it('changes no other group', () => {
          expect(Object.keys(stored())).toEqual(['my-group', groupPath]);
          expect(stored()['my-group']).toEqual({ enabled: true, boundary: 'DENY' });
        });
      },
    );

    describe('when the browser refuses to store the value', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'other-group': { enabled: true } }));
        jest.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
          throw new Error('QuotaExceededError');
        });
      });

      it('fails, and leaves what was stored', () => {
        expect(() => enable('my-group', 'ALL')).toThrow('QuotaExceededError');
        expect(stored()).toEqual({ 'other-group': { enabled: true } });
      });
    });
  });

  describe('claudeIntegrationDisable', () => {
    const disable = (groupPath) => resolvers.Mutation.claudeIntegrationDisable(null, { groupPath });
    const disabledPayload = (boundary) => ({
      __typename: 'ClaudeIntegrationDisablePayload',
      claudeIntegration: {
        __typename: 'ClaudeIntegration',
        id: 'my-group',
        enabled: false,
        boundary,
      },
      errors: [],
    });

    describe('when the group is enabled with a boundary', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'my-group': { enabled: true, boundary: 'DENY' } }));
      });

      it('turns the group off and keeps its boundary', () => {
        disable('my-group');

        expect(stored()).toEqual({ 'my-group': { enabled: false, boundary: 'DENY' } });
      });

      it('answers with the integration, its boundary and no errors', () => {
        expect(disable('my-group')).toEqual(disabledPayload('DENY'));
      });

      it('is read back as not enabled, with that boundary', () => {
        disable('my-group');

        expect(resolve('my-group')).toMatchObject({ enabled: false, boundary: 'DENY' });
      });
    });

    describe('when the group is already off', () => {
      beforeEach(() => {
        store(JSON.stringify({ 'my-group': { enabled: false, boundary: 'ALLOW' } }));
      });

      it('answers without errors and changes nothing', () => {
        expect(disable('my-group')).toEqual(disabledPayload('ALLOW'));
        expect(stored()).toEqual({ 'my-group': { enabled: false, boundary: 'ALLOW' } });
      });
    });

    describe('when the group was never set up', () => {
      it('stores it as off and answers with the default boundary', () => {
        expect(disable('my-group')).toEqual(disabledPayload('ALL'));
        expect(stored()).toEqual({ 'my-group': { enabled: false } });
      });
    });

    describe('when another group is stored', () => {
      beforeEach(() => {
        store(
          JSON.stringify({
            'other-group': { enabled: true, boundary: 'DENY' },
            'my-group': { enabled: true, boundary: 'ALL' },
          }),
        );
      });

      it('keeps it as it was', () => {
        disable('my-group');

        expect(stored()).toEqual({
          'other-group': { enabled: true, boundary: 'DENY' },
          'my-group': { enabled: false, boundary: 'ALL' },
        });
      });
    });

    describe.each(['not json', 'null', '[]', '["a"]', '"text"', '7'])(
      'when the stored value is %s',
      (value) => {
        beforeEach(() => {
          store(value);
        });

        it('replaces it with only this group, turned off', () => {
          expect(disable('my-group')).toEqual(disabledPayload('ALL'));
          expect(stored()).toEqual({ 'my-group': { enabled: false } });
        });
      },
    );

    describe.each([null, 'text', 7, true, ['a']])(
      'when the group is stored as %j',
      (integration) => {
        beforeEach(() => {
          store(JSON.stringify({ 'my-group': integration }));
        });

        it('replaces it with a group that is off', () => {
          disable('my-group');

          expect(stored()).toEqual({ 'my-group': { enabled: false } });
        });
      },
    );

    describe.each(['constructor', 'toString', '__proto__', 'my-group/subgroup'])(
      'for a group named %s',
      (groupPath) => {
        beforeEach(() => {
          store(
            `{"my-group":{"enabled":true,"boundary":"DENY"},"${groupPath}":{"enabled":true,"boundary":"ALLOW"}}`,
          );
          disable(groupPath);
        });

        it('is read back as not enabled, with its boundary', () => {
          expect(resolve(groupPath)).toMatchObject({ enabled: false, boundary: 'ALLOW' });
        });

        it('changes no other group', () => {
          expect(Object.keys(stored())).toEqual(['my-group', groupPath]);
          expect(stored()['my-group']).toEqual({ enabled: true, boundary: 'DENY' });
        });
      },
    );
  });
});
