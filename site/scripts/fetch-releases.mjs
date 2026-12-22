#!/usr/bin/env node
/**
 * Adds the newest published Windows release to site/data/releases.json at
 * build time, so the install card offers the real installers and portable
 * executables instead of an empty state.
 *
 * Every field is copied from the GitHub Releases API and the release's own
 * SHA256SUMS.txt; nothing is guessed. Drafts and prereleases are ignored. If
 * the API cannot be reached, or the release is incomplete, the committed file
 * is left exactly as it is and the build carries on with it.
 */
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const REPOSITORY = 'Ding-Ding-Projects/material-gitlab';
const RELEASES_PAGE = `https://github.com/${REPOSITORY}/releases`;
const manifestPath = fileURLToPath(new URL('../data/releases.json', import.meta.url));

/** Parse SHA256SUMS.txt lines of the form "<name> <HASH>" into a name -> lowercase hash map. */
export function parseSums(text) {
  const sums = new Map();
  for (const line of String(text).split(/\r?\n/)) {
    const match = line.trim().match(/^(\S+)\s+([0-9a-fA-F]{64})$/);
    if (match) sums.set(match[1], match[2].toLowerCase());
  }
  return sums;
}

/** Build one windows-app manifest entry from a GitHub release object and its parsed checksums, or null. */
export function buildWindowsEntry(release, sums, now = new Date().toISOString()) {
  if (!release || release.draft || release.prerelease) return null;
  if (typeof release.tag_name !== 'string' || !release.tag_name.startsWith('windows-')) return null;
  if (typeof release.target_commitish !== 'string' || !/^[0-9a-f]{40}$/.test(release.target_commitish)) return null;
  const assets = (release.assets || [])
    .filter((asset) => /-(Setup|Portable)\.exe$/.test(asset.name) && sums.has(asset.name) && asset.size > 0)
    .filter((asset) => typeof asset.browser_download_url === 'string' && asset.browser_download_url.startsWith(`${RELEASES_PAGE}/download/`))
    .map((asset) => ({ name: asset.name, url: asset.browser_download_url, sha256: sums.get(asset.name), bytes: asset.size }));
  if (!assets.length) return null;
  return {
    kind: 'windows-app',
    version: release.tag_name,
    commit: release.target_commitish,
    tag: release.tag_name,
    releaseUrl: `${RELEASES_PAGE}/tag/${release.tag_name}`,
    assets,
    image: null,
    verified: { by: 'Pages build', at: now, method: 'GitHub Releases API and the release SHA256SUMS.txt' },
  };
}

async function api(path) {
  const headers = { 'User-Agent': 'material-gitlab-pages-build', Accept: 'application/vnd.github+json' };
  if (process.env.GH_TOKEN) headers.Authorization = `Bearer ${process.env.GH_TOKEN}`;
  const response = await fetch(`https://api.github.com/repos/${REPOSITORY}/${path}`, { headers });
  if (!response.ok) throw new Error(`GitHub API ${path} answered ${response.status}`);
  return response.json();
}

async function main() {
  const releases = await api('releases?per_page=30');
  const release = releases.find((candidate) => !candidate.draft && !candidate.prerelease && candidate.tag_name?.startsWith('windows-'));
  if (!release) { console.log('No published Windows release yet; keeping the committed manifest.'); return; }
  const sumsAsset = release.assets.find((asset) => asset.name === 'SHA256SUMS.txt');
  if (!sumsAsset) { console.log(`${release.tag_name} has no SHA256SUMS.txt; keeping the committed manifest.`); return; }
  const sumsResponse = await fetch(sumsAsset.browser_download_url, { headers: { 'User-Agent': 'material-gitlab-pages-build' } });
  if (!sumsResponse.ok) throw new Error(`SHA256SUMS.txt answered ${sumsResponse.status}`);
  const entry = buildWindowsEntry(release, parseSums(await sumsResponse.text()));
  if (!entry) { console.log(`${release.tag_name} is incomplete; keeping the committed manifest.`); return; }
  const manifest = JSON.parse(await readFile(manifestPath, 'utf8'));
  manifest.entries = [entry, ...manifest.entries.filter((existing) => existing.kind !== 'windows-app')];
  manifest.updatedAt = entry.verified.at;
  await writeFile(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  console.log(`Added ${entry.tag} with ${entry.assets.length} Windows downloads.`);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  main().catch((error) => { console.warn(`Could not read the Windows release (${error.message}); keeping the committed manifest.`); });
}
