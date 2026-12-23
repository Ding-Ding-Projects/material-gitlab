# Policy store mount

Each policy store entry (list, detail, editor) mounts through `mount(el, mountProps)`, where
`mountProps` has the six keys of the
[ADR 006 mount contract](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/mfe_platform/decisions/006_mount_contract/):
`context`, `clients`, `props`, `features`, `preferences` and `services`.
The app stays in the monolith. This layout prepares it for extraction.

## File roles

| Role | File | Reads |
| --- | --- | --- |
| Page facts | the policy store views, through `policy_store_mount_props` | Rails: routes, abilities, GIDs |
| Host | `init_mount.js`, called by `init_list.js`, `init_detail.js`, `init_editor.js` | `el.dataset.mountProps`, `gon`, the document, Sentry, tracking, `createDefaultClient` |
| Expose (one per entry) | `mount_list.js`, `mount_detail.js`, `mount_editor.js`, sharing `mount_entry.js` | MountProps only |
| Container | `components/policy_store_container.vue` | `context`, `props`, `services` |
| App | the entry apps and their children | what the container and the mount provide |

Only the host file reads the page or monolith globals: components report errors and read flags
through the `services` and `features` the mount provides.

## MountProps

| Key | Content | Filled by |
| --- | --- | --- |
| `context.resources` | `{ id, fullPath }` with GIDs, outermost first. A group page sends its group, a project page its parent group (if any) then the project, an organization page none. | helper |
| `context.basePath` | the policy store list URL of the page's container | helper |
| `props` | the entry's page facts: list `emptyListSvgPath`, `newPolicyPath` (group, organization), `canCreatePolicy` (organization); detail `policyId`, `canUpdatePolicy`, `canDeletePolicy`, `editPath`; editor `policyId` (edit page only); `organizationId` wherever the view sends it | view |
| `clients` | `{ graphql }`: the Apollo client | host |
| `features` | `{ ai_agent_tool_call_policies }`, from the value the controller pushes | host |
| `preferences` | `{ locale, theme }` | host |
| `services` | `{ reportError(error, context?), track(event, data?) }` | host |

The view writes `context` and `props` as one `data-mount-props` JSON attribute, built by
`policy_store_mount_props(container, props)` in `Govern::PoliciesHelper`. The host adds
the other keys, freezes the object and each key, and calls `mount`.

## Container rule

The container decides once, before any request, which query the page reads:

| Innermost resource | `props.organizationId` | Container | `listPath` |
| --- | --- | --- | --- |
| `Group` | any | group, `namespace(fullPath:)` | `basePath` |
| `Project` | any | project, `namespace(fullPath:)` | blank: no detail page, so rows stay unlinked |
| none | present | organization, `organization(id:)` | `basePath` |
| none, or another type | absent | none: renders nothing, reports one error | |

It provides the entry props under their own names, then `namespaceType`, `namespacePath`,
`organizationId` and `listPath`, which win over entry props of the same name.
`mount_entry.js` provides `features` and `services`.

## Integration harness

The MSW suite in `ee/spec/frontend/integration/policy_store` calls `mount` directly, with
MountProps built by `buildMountProps` in `test_support/harness.js`, the way a standalone host
would. The request specs pin what each view writes in `data-mount-props`.

## For security_orchestration

S11 copies these roles under `security_orchestration`. It does not import these files:
policy store and security orchestration stay independent.
