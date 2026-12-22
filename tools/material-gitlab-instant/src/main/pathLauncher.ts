// Puts the app's own command on the user's PATH through one launcher in a fixed per-user folder.
// Per-user only (no administrator prompt). Other PATH entries are never touched, an update never
// adds a second entry, and uninstall removes only this app's launcher, and the folder's PATH
// entry only when no other launcher is left in it.
// The same file lives in tools/material-gitlab-deployer/src/core/pathLauncher.ts; keep them equal.

export const LAUNCHER_DIR_NAME = 'MaterialGitLab\\bin';

const norm = (entry: string) => entry.trim().replace(/[\\/]+$/, '').toLowerCase();

/** PATH with `dir` added once at the end. Returns the input unchanged when it is already there. */
export function addToPath(pathValue: string, dir: string): string {
  const parts = pathValue.split(';').filter((p) => p.trim() !== '');
  if (parts.some((p) => norm(p) === norm(dir))) return pathValue;
  return [...parts, dir].join(';');
}

/** PATH with every entry equal to `dir` removed; everything else kept in order. */
export function removeFromPath(pathValue: string, dir: string): string {
  const parts = pathValue.split(';').filter((p) => p.trim() !== '');
  const kept = parts.filter((p) => norm(p) !== norm(dir));
  return kept.length === parts.length ? pathValue : kept.join(';');
}

/** The .cmd launcher text: starts the installed app through Squirrel's Update.exe. */
export function launcherScript(updateExe: string, exeName: string): string {
  return `@echo off\r\n"${updateExe}" --processStart "${exeName}" --process-start-args %*\r\n`;
}
