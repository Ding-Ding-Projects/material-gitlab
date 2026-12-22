# Publishes a local build-installer.bat result as a normal GitHub release, the same way the
# Windows release workflow does: a unique tag, the installer files, SHA256SUMS.txt and notes,
# bound to one pushed commit. It refuses before uploading on a dirty tree, a commit that is not
# pushed, a tag that already exists or a missing file, and reads the release back afterwards.
# Skips (exit 0) when the GitHub CLI is missing or not signed in, saying why.
param(
  [Parameter(Mandatory = $true)][string]$App,
  [Parameter(Mandatory = $true)][string[]]$Files
)
$ErrorActionPreference = 'Stop'
$repoRoot = (git rev-parse --show-toplevel).Trim()
Set-Location $repoRoot

function Refuse([string]$why) { Write-Host "[release] REFUSED: $why Nothing was uploaded."; exit 4 }

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Write-Host '[release] SKIPPED: the GitHub CLI (gh) is not installed. Install it and sign in with: gh auth login'; exit 0 }
gh auth status *> $null
if ($LASTEXITCODE -ne 0) { Write-Host '[release] SKIPPED: the GitHub CLI is not signed in. Run: gh auth login'; exit 0 }

$dirty = git status --porcelain --untracked-files=no
if ($dirty) { Refuse 'the working tree has uncommitted changes. Commit and push them first.' }
$sha = (git rev-parse HEAD).Trim()
git fetch --quiet origin
$remotes = git branch -r --contains $sha
if (-not $remotes) { Refuse "commit $($sha.Substring(0,12)) is not pushed to origin yet." }

foreach ($f in $Files) { if (-not (Test-Path -LiteralPath $f -PathType Leaf) -or (Get-Item -LiteralPath $f).Length -le 0) { Refuse "expected file is missing or empty: $f" } }

$repo = ((git remote get-url origin).Trim() -replace '^.*github\.com[:/]', '' -replace '\.git$', '')
$tag = "local-$App-$(Get-Date -Format 'yyyyMMdd-HHmmss')-$($sha.Substring(0,12))"
gh api "repos/$repo/releases/tags/$tag" *> $null
if ($LASTEXITCODE -eq 0) { Refuse "release $tag already exists." }

$work = Join-Path $env:TEMP "mg-local-release-$tag"
New-Item -ItemType Directory -Force -Path $work | Out-Null
$sums = foreach ($f in $Files) { "$((Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLowerInvariant())  $(Split-Path -Leaf $f)" }
$sumsPath = Join-Path $work 'SHA256SUMS.txt'
Set-Content -LiteralPath $sumsPath -Value ($sums -join "`n") -Encoding ascii
$appDir = Get-ChildItem -Directory -Path tools | Where-Object { $_.Name -eq $App } | Select-Object -First 1
$lines = 0
if ($appDir) { $lines = (git ls-files -- "tools/$App/src" | ForEach-Object { (Get-Content -LiteralPath $_ | Measure-Object -Line).Lines } | Measure-Object -Sum).Sum }
$notesPath = Join-Path $work 'notes.md'
@"
Local build of $App from commit $sha, built and published on this computer with build-installer.bat.

The installers are unsigned, so Windows may show an unknown-publisher or SmartScreen warning.
Check each download against SHA256SUMS.txt.

Source lines in tools/$App/src at this commit: $lines

``````
$($sums -join "`n")
``````
"@ | Set-Content -LiteralPath $notesPath -Encoding utf8

gh release create $tag --repo $repo --target $sha --title "Local $App $tag" --notes-file $notesPath @Files $sumsPath
if ($LASTEXITCODE -ne 0) { throw 'gh release create failed.' }

$release = gh api "repos/$repo/releases/tags/$tag" | ConvertFrom-Json
if ($release.draft -or $release.target_commitish -ne $sha) { throw 'The published release does not point at the expected commit.' }
foreach ($f in @($Files + $sumsPath)) {
  $name = (Split-Path -Leaf $f) -replace ' ', '.'
  $asset = $release.assets | Where-Object { $_.name -eq $name -or $_.name -eq (Split-Path -Leaf $f) } | Select-Object -First 1
  if (-not $asset -or [int64]$asset.size -ne (Get-Item -LiteralPath $f).Length) { throw "The published release is missing $name or its size differs." }
}
Write-Host "[release] Published and read back: $($release.html_url)"
Remove-Item -Recurse -Force $work
exit 0
