# frozen_string_literal: true

Gitlab::Seeder.quiet do
  # Project.not_mass_generated is empty in the run-dev-fixtures job.
  issue = Issue.joins(:project).merge(Project.not_mass_generated).order(:id).first || Issue.order(:id).first
  next puts "\nSkipped work_item_agent_plan_versions: no issue" unless issue

  plan = WorkItems::AgentPlan.find_by(work_item_id: issue.id)
  if plan
    puts "\nFound the work_item_agent_plans row of issue #{issue.id}"
  else
    # The model writes the content to object storage, which insert_all cannot do.
    plan = WorkItems::AgentPlan.create!(
      work_item_id: issue.id, content: "## Plan\n\n- Seeded step", ai_planning_enabled: true
    )
    puts "\nCreated the work_item_agent_plans row of issue #{issue.id}"
  end

  # Earlier fixtures, such as 99_ai_project_memories, seed the workflows.
  workflow_id = Ai::DuoWorkflows::Workflow.where(project_id: issue.project_id).order(:id).pick(:id) ||
    Ai::DuoWorkflows::Workflow.order(:id).pick(:id)
  puts "\nNo workflow for work_item_agent_plan_versions.workflow_id" unless workflow_id

  versions = WorkItems::AgentPlanVersion.where(work_item_id: issue.id)

  # A version whose object storage write failed, by a deleted user in a deleted workflow.
  if versions.where(content_file: nil).exists?
    puts "\nFound the work_item_agent_plan_versions row with no content file"
  else
    WorkItems::AgentPlanVersion.insert_all([{
      work_item_id: issue.id, namespace_id: plan.namespace_id, created_at: Time.current,
      author_id: nil, workflow_id: nil, content_file: nil,
      content_file_store: ObjectStorage::Store::LOCAL
    }])
    puts "\nInserted the work_item_agent_plan_versions row with no content file"
  end

  # The plan names this version as its current version.
  current_version = versions.find_by(author_id: issue.author_id)
  if current_version
    puts "\nFound the work_item_agent_plan_versions row by the issue author"
  else
    current_version = WorkItems::AgentPlanVersion.create!(
      agent_plan: plan, content: plan.content.presence || '## Plan', author_id: issue.author_id,
      workflow_id: workflow_id
    )
    puts "\nCreated the work_item_agent_plan_versions row by the issue author"
  end

  if plan.current_version_id == current_version.id
    puts "\nFound the current version of the work_item_agent_plans row"
  else
    plan.update_column(:current_version_id, current_version.id)
    puts "\nSet the current version of the work_item_agent_plans row"
  end
end
