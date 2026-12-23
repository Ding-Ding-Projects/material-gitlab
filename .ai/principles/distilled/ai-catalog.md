---
source_checksum: 1c4dc3c510d91dbd
distilled_at_sha: 4a759c4efdd1f1d9e1ec19e43bd1e438a1f25c1d
---
<!-- Auto-generated from docs.gitlab.com by gitlab-ai-principles-distiller — do not edit manually -->

# AI Catalog Principles

## Checklist

### Checking Where an Item Is Used

- Check that an item is allowed in the target project or group before using it there; DO NOT rely on permission checks for this: item permissions such as `read_ai_catalog_item` check only the user, and `execute_ai_catalog_item` on a project or group isn't specific to any item.
- Enforce item visibility: `public` items work anywhere, `private` items only in the managing project, `restricted` items only in the top-level group of the managing project.
- Enforce the group hierarchy confinement setting (foundational items are always public and exempt from confinement), including for items a project turned on before the setting changed.
- Enforce the item type settings (`duo_custom_agents_enabled`, `duo_custom_flows_enabled`, `duo_external_agents_enabled`), and read them from the top-level group where the item is used, not the group that manages the item.
- Re-check where an item is used each time it runs, not only when it is saved or turned on; repeat the checks when a session resumes and for items that another item references.
- When a session resumes, find the consumer with `ItemConsumersFinder` from the workflow's project and item. See `API::Ai::DuoWorkflows::Workflows#find_catalog_consumer_for_workflow!`.
- DO NOT rely on the consumer `enabled` column to turn an item off. Every consumer is created with `enabled: true`.
- Look up the consumer with `Ai::Catalog::ItemConsumersFinder` (pass `project_id` and `item_id`), return early when there is none, then check `execute_ai_catalog_item` on `consumer.authorization_subject(project: project)`, not on the consumer itself. This covers visibility, confinement, and the item type settings: the finder leaves out blocked consumers, and `ItemConsumerPolicy` checks them again when the item runs. Foundational chat agents have no consumer and use settings instead. See `Ai::DuoWorkflows::CreateWorkflowService#check_agentic_chat_access`.
- When a request includes an item consumer ID, look up the consumer through `ItemConsumersFinder` scoped by `project_id` with `.find_by(id: consumer_id)`. DO NOT use `ItemConsumer.find` and then authorize the result (`ItemConsumerPolicy` checks the consumer against its own project or group, not the request's project).
- Use `consumer.pinned_version` to get the version a consumer runs; a `nil` `pinned_version_prefix` selects the latest version, and a non-nil prefix names an exact version. If `consumer.pinned_version` returns `nil`, do not fall back to the latest version.
- Call `item.resolve_version(value, track_missing: false)` for versions that come from user input and handle a `nil` result (otherwise a missing version raises in development and test).
- DO NOT expect consumers for projects in a personal namespace; `ItemConsumers::CreateService` rejects projects that don't belong to a group.

### Items Without a Consumer

- DO NOT require a consumer for an item that another item references (such as an agent referenced by a flow); only the referencing item needs a consumer.
- Check a referenced item against the project where the referencing item runs: `read_ai_catalog_item` allowed, not `blocked_by_namespace_restriction?`, not `outside_restricted_hierarchy?`, private items only in their own project, and the item type settings on `project.root_ancestor`. Also reject a hidden item (`item.deleted?`) when adding a new reference.
- Reuse `Ai::Catalog::Flows::ReferenceChecks` for agents referenced by a flow. It runs every check except the item type settings (`ResolveWorkflowItemsService#sub_item` adds the custom agents check), and also requires the agent to be at least as visible as the flow.

### Hidden Items

- Hidden items (`deleted_at` set, `item.deleted?`) are removed from the catalog but keep running where already turned on. `ItemsFinder`, `ProjectItemsFinder`, `GroupItemsFinder`, and `ItemConsumer` validation already leave them out; DO NOT add deletion checks after them.
- DO NOT treat hidden items as inaccessible everywhere: `ItemConsumersFinder` still returns their consumers, and `read_ai_catalog_item` still passes, so users can view a hidden item by ID.
- When code loads an item another way, such as by ID, decide whether a hidden item belongs: reject it when adding a new reference, but DO NOT block running an item through an existing consumer or reference.
- Known bug, DO NOT copy it in new code: when a session runs, `ResolveWorkflowItemsService` refuses a hidden flow and `Flows::ReferenceChecks` refuses any hidden agent that a flow references, and updates to the definition or a higher visibility fail for a flow that references a hidden agent, because `Flows::ReferenceResolver` runs the same checks. See https://gitlab.com/gitlab-org/gitlab/-/work_items/648308.

### Preloading Policy Data

- Preload policy data before authorizing a list of consumers with `Ai::Catalog::Preloaders::ItemConsumerPolicyPreloader`, and for a list of items with `Ai::Catalog::Preloaders::ItemPolicyPreloader`.
- Check `read_ai_catalog_item_consumer`, not `execute_ai_catalog_item`, when listing the items available in a project (the execute check's `foundational_flow_blocked` condition can call the AI gateway for foundational flows).

### Direct and Inherited Item Consumers

- Know the two consumer kinds: a `direct` consumer turns an item on for one project and has a parent `direct` consumer on the top-level group; an `inheritance` consumer on a top-level group turns the item on for every project in the hierarchy, including projects created later, and those projects have no consumers of their own.
- Decide explicitly whether to include inheritance consumers in every caller that finds consumers for a project. `ItemConsumersFinder` includes them by default when `project_id` is passed and `ai_catalog_group_inherited_consumers` is on; pass `include_inherited: false` to leave them out.
- DO NOT use `group_id` to determine the consumer kind (`direct` or `inheritance`); a top-level group consumer can be either, and a group has at most one consumer per item.
- DO NOT use the `ai_catalog_item_consumers` association on a project to find all items turned on for the project; it excludes the inheritance consumer on the top-level group.
- Check `consumer.project_id == project.id` before updating or deleting a consumer on behalf of one project, because `ItemConsumers::UpdateService` and `DestroyService` change whichever consumer they receive and changing an inheritance consumer affects every project in the hierarchy.
- Check only `direct` consumers for foundational flows; they don't support group inheritance and `ItemConsumers::CreateService` rejects `inheritance` for them.
- Use the top-level group as the actor for the `ai_catalog_group_inherited_consumers` feature flag.

### Service Accounts

- Only flows and external agents have a service account. Read it with `consumer.active_service_account`, which falls back to the parent consumer. DO NOT read `consumer.service_account` directly: it is always `nil` on a project consumer.

### Authorizing Item Consumers

- Check `read_ai_catalog_item_consumer` and `execute_ai_catalog_item` on the subject returned by `consumer.authorization_subject(project: project)`, not on the consumer itself (otherwise project members who aren't group members are denied for inheritance consumers).
- Set `context.scoped_set!(:ai_catalog_authorizing_project, project)` in GraphQL resolvers that return consumers for a project; `Types::Ai::Catalog::ItemConsumerType` uses it to build the authorization subject and clears it for nested fields.
- Require `admin_ai_catalog_item_consumer` on the top-level group to change or delete an inheritance consumer; the authorization subject does not grant it through the project.

### Identifying Item Types

- Identify the item type with item predicates (`custom_agent?`, `custom_flow?`, `foundational_flow?`, `third_party_flow?`). DO NOT infer the type from other values (for example, use `workflow.ai_catalog_item_version&.item&.custom_flow?` and not `!item.foundational?`).
- Remember that `flow?` and `third_party_flow?` are true for both custom and foundational items of that type, and `agent?` is true for custom agents and for foundational chat agents with a row on GitLab.com; foundational chat agents defined only in code have the separate `foundational_agent` item type. Narrow a type with the `custom_` and `foundational_` predicates (such as `custom_flow?`, `foundational_chat_agent?`, or `foundational_third_party_flow?`). `foundational_agent?` checks for the `foundational_agent` item type, not whether an agent is foundational, so it is always false when `agent?` is true; to find a foundational chat agent stored as an `agent` row, use `foundational_chat_agent?`. External agents use the `third_party_flow` item type, so `flow?` is false for them.
- DO NOT hardcode the ID of a foundational item; IDs differ between GitLab.com and other instances, and `Item#foundational_chat_agent?` and `Item::FOUNDATIONAL_EXTERNAL_AGENT_IDS` work only on GitLab.com.
- Find a foundational flow with the generated accessor for its reference (such as `Ai::Catalog::FoundationalFlow.code_review_v1`), or the `Item.with_foundational_flow_reference` scope for items. DO NOT call `find_by_reference` with a hardcoded reference (flagged by the `Gitlab/Ai/AvoidFoundationalFlowStringLookup` cop).
- Read foundational flow attributes from `Item#foundational_flow`, not from the item row (which holds only a name, description, and placeholder definition and exists only after foundational flows are synced for a group).
- Expect foundational flow runs to start from several services; each creates the workflow through `Ai::DuoWorkflows::CreateWorkflowService`, and the GitLab Duo Workflow Service runs its own definition of the flow.
- Handle lists of items that include foundational chat agents without rows (`Item.include_foundational_items` adds them with a `nil` ID and a `reference`).
- DO NOT reload, update, or look up by ID the in-memory foundational chat agent consumers that `ItemConsumersFinder` builds with negative IDs when `include_foundational_consumers: true` (GitLab.com only).

### Validating Item Versions

- DO NOT set `dws_flow_config_validated` manually; the agent and flow create and update services set it after the GitLab Duo Workflow Service validates the definition. Exception: definitions that were already validated or that GitLab generates (as `ItemVersions::RestoreService` and `WrappedAgentFlowBuilder` do). Only custom agent and custom flow versions need this validation.

### Logging

- Log with `Ai::Catalog::Logger` in code for `feature_category: :ai_catalog_curation`: include `Ai::Catalog::Loggable` and call `ai_catalog_logger` instead of building a logger.
- Pass the consumer, item, or version to `ai_catalog_logger.context(...)` instead of logging their attributes yourself. When you pass a consumer, the logger also logs its item and pinned version.
- Pass `message:` as a keyword argument to the logger methods (for example `ai_catalog_logger.error(message: '...', error_message: ...)`).

## Authoritative sources

For the full picture, see:

- doc/development/duo_agent_platform/ai_catalog.md

