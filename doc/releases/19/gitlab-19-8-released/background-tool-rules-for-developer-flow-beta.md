---
title: Background tool rules for the Developer Flow (beta)
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
tier: [ Premium, Ultimate ]
stage: software_supply_chain_security
documentation_link: "../../../user/ai-governance/tool-governance"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274793
categories: [ AI Governance ]
weight: 60
---

Previously, in the background, the Developer Flow followed the {{< ui text="AiGovernance|On GitLab" >}} rules
in [agent tool governance](../../../user/ai-governance/tool-governance.md).

The Developer Flow now follows {{< ui text="AiGovernance|Automated DAP flows" >}} rules:

- If a rule blocks `run_command`, or every file tool, the flow does not start.
  If `run_command` is blocked, allow it for {{< ui text="AiGovernance|Automated DAP flows" >}}.
  If all file tools are blocked, allow at least one.
- The flow runs without the other blocked tools.
- If a tool has no {{< ui text="AiGovernance|Automated DAP flows" >}} rule, {{< ui text="AiToolRuleMode|Ask" >}}
  or {{< ui text="AiToolRuleMode|Deny" >}} for {{< ui text="AiGovernance|On GitLab" >}} still blocks the tool.

{{< ui text="AiToolRuleMode|Allow" >}} for {{< ui text="AiGovernance|Automated DAP flows" >}} overrides
{{< ui text="AiToolRuleMode|Ask" >}} or {{< ui text="AiToolRuleMode|Deny" >}} for {{< ui text="AiGovernance|On GitLab" >}} in the same rule,
but a stricter project rule still applies.
On GitLab Self-Managed and GitLab Dedicated, review your rules before you upgrade.
