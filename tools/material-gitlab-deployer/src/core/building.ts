// "Update coming soon": turns GitHub Actions data for the Windows release workflow into a small,
// safe summary the window can show while a newer build is being made but not yet published.
// Pure functions only; main.ts does the network calls.

export const BUILD_REPO = 'Ding-Ding-Projects/material-gitlab';
export const BUILD_WORKFLOW = 'windows-release.yml';
export const RUNS_API = `https://api.github.com/repos/${BUILD_REPO}/actions/workflows/${BUILD_WORKFLOW}/runs?branch=main&per_page=10`;
export const jobsApi = (runId: number) => `https://api.github.com/repos/${BUILD_REPO}/actions/runs/${runId}/jobs?per_page=50`;

type ApiRun = { id: number; run_number: number; status: string; conclusion: string | null; head_sha: string; created_at: string; run_started_at?: string; updated_at: string; html_url: string; display_title?: string };
type ApiStep = { name: string; status: string; conclusion: string | null; number: number; started_at?: string | null; completed_at?: string | null };
type ApiJob = { name: string; status: string; conclusion: string | null; html_url: string; started_at?: string | null; completed_at?: string | null; steps?: ApiStep[] };

export type StepState = 'waiting' | 'running' | 'done' | 'failed' | 'skipped';
export type BuildStep = { name: string; state: StepState; url: string };
export type BuildJob = { name: string; state: StepState; url: string; steps: BuildStep[]; done: number; total: number };
export type Building =
  | { state: 'none' }
  | { state: 'unknown'; reason: string }
  | { state: 'disabled'; scope: 'user' | 'organization' | 'repository' | 'account'; account: string; message: string; doing: string; settingsUrl: string }
  | { state: 'building'; run: number; sha: string; title: string; startedAt: string; url: string; estimateMinutes: number | null; jobs: BuildJob[]; done: number; total: number; failedAt: string | null };

export function stepState(status: string, conclusion: string | null): StepState {
  if (status === 'completed') {
    if (conclusion === 'success') return 'done';
    if (conclusion === 'skipped' || conclusion === 'neutral') return 'skipped';
    return 'failed';
  }
  return status === 'in_progress' ? 'running' : 'waiting';
}

const SAFE_URL = /^https:\/\/github\.com\/Ding-Ding-Projects\/material-gitlab\/(actions\/runs|runs)\/\d+/;
const safe = (url: string) => (SAFE_URL.test(url) ? url : `https://github.com/${BUILD_REPO}/actions`);

/** Average minutes of the last few successful runs, or null when there are none to go on. */
export function estimateMinutes(runs: ApiRun[]): number | null {
  const spans = runs
    .filter((r) => r.status === 'completed' && r.conclusion === 'success')
    .slice(0, 5)
    .map((r) => (Date.parse(r.updated_at) - Date.parse(r.run_started_at ?? r.created_at)) / 60000)
    .filter((m) => Number.isFinite(m) && m > 0);
  return spans.length ? Math.round(spans.reduce((a, b) => a + b, 0) / spans.length) : null;
}

/** The newest run that is still going on main, if its commit is not the one already installed. */
export function pickBuilding(runs: ApiRun[], installedSha: string): ApiRun | null {
  const live = runs.find((r) => r.status !== 'completed');
  if (!live) return null;
  if (installedSha && live.head_sha.startsWith(installedSha)) return null;
  return live;
}

export function summarize(run: ApiRun, jobs: ApiJob[], runs: ApiRun[]): Building {
  const out: BuildJob[] = jobs.map((job) => {
    const steps = (job.steps ?? []).map((s) => ({ name: s.name, state: stepState(s.status, s.conclusion), url: safe(`${job.html_url}#step:${s.number}:1`) }));
    return { name: job.name, state: stepState(job.status, job.conclusion), url: safe(job.html_url), steps, done: steps.filter((s) => s.state === 'done' || s.state === 'skipped').length, total: steps.length };
  });
  const failed = out.flatMap((j) => j.steps.filter((s) => s.state === 'failed').map((s) => `${j.name} › ${s.name}`))[0] ?? null;
  return {
    state: 'building',
    run: run.run_number,
    sha: run.head_sha.slice(0, 12),
    title: (run.display_title ?? '').slice(0, 140),
    startedAt: run.run_started_at ?? run.created_at,
    url: safe(run.html_url),
    estimateMinutes: estimateMinutes(runs),
    jobs: out,
    done: out.reduce((a, j) => a + j.done, 0),
    total: out.reduce((a, j) => a + j.total, 0),
    failedAt: failed,
  };
}

/**
 * GitHub says Actions is disabled for a user, an organization or a repository, most often as an
 * HTTP 422. Returns the details to show, or null for every other error (which stays ordinary).
 */
export function classifyActionsError(status: number, body: string, doing: string): Building | null {
  if (status !== 422 && status !== 403) return null;
  let message = '';
  try { message = String(JSON.parse(body)?.message ?? ''); } catch { message = body.slice(0, 300); }
  if (!/actions\b[^.]*\b(is|are|has been|have been)\s+disabled/i.test(message)) return null;
  const owner = BUILD_REPO.split('/')[0];
  const scope = /organi[sz]ation/i.test(message) ? 'organization' : /repositor/i.test(message) ? 'repository' : /\buser\b/i.test(message) ? 'user' : 'account';
  const account = scope === 'repository' ? BUILD_REPO : owner;
  const settingsUrl = scope === 'repository' ? `https://github.com/${BUILD_REPO}/settings/actions` : scope === 'organization' ? `https://github.com/organizations/${owner}/settings/actions` : 'https://github.com/settings/billing';
  // Only GitHub's own sentence is kept; no token or header ever reaches the window.
  return { state: 'disabled', scope, account, message: message.replace(/\s+/g, ' ').slice(0, 300), doing, settingsUrl };
}
