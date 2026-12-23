---
stage: Plan
group: Work Items
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: Unify Circuit
description: "Configure GitLab to send event notifications to Unify Circuit conversations."
---

{{< details >}}

- Tier: Free, Premium, Ultimate
- Offering: GitLab.com, GitLab Self-Managed, GitLab Dedicated

{{< /details >}}

The Unify Circuit integration sends notifications from GitLab to a Circuit conversation.

## Set up Unify Circuit

In Unify Circuit, [add a webhook](https://www.circuit.com/unifyportalfaqdetail?articleId=164448) and
copy its URL.

In GitLab:

1. In the top bar, select {{< ui text="Search or go to" >}} and find your project.
1. In the left sidebar, select {{< ui text="Settings" >}} > {{< ui text="Integrations" >}}.
1. Select **Unify Circuit**.
1. Under {{< ui text="Enable integration" >}}, select the {{< ui text="Active" >}} checkbox.
1. Select the checkboxes corresponding to the GitLab events you want to receive in Unify Circuit.
1. In **Webhook**, paste the URL that you copied from Unify Circuit.
1. Select the **Notify only broken pipelines** checkbox to notify only on failures.
1. Select the **Notify only when pipeline status changes** checkbox to send notifications only when the pipeline status for the ref changes.
1. In the {{< ui text="Integrations|Branches for which notifications are to be sent" >}} dropdown list, select which types of branches to send notifications for.
1. Optional. Select {{< ui text="Test settings" >}}.
1. Select {{< ui text="Save changes" >}}.

Your Unify Circuit conversation now starts receiving GitLab event notifications.
