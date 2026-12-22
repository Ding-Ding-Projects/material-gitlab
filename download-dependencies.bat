@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem Fetches every dependency needed to build, run and test the desktop apps and the site, into
rem user-scoped folders, pinned and digest-checked against dependencies.lock.json.
rem Idempotent: a second run reuses what is already verified. Stops at the first real failure.
rem   download-dependencies.bat            fetch Node.js, then npm ci in each app and the site
rem   download-dependencies.bat /s         same, with less output (also --silent or SILENT=1)
rem   download-dependencies.bat --gitlab   also run yarn install for the GitLab frontend (large)

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "SILENT_MODE=0"
set "GITLAB=0"
if /I "%SILENT%"=="1" set "SILENT_MODE=1"
for %%A in (%*) do (
  if /I "%%~A"=="/s" set "SILENT_MODE=1"
  if /I "%%~A"=="--silent" set "SILENT_MODE=1"
  if /I "%%~A"=="--gitlab" set "GITLAB=1"
)

echo [PHASE] Node.js
set "PS=powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command"
for /f "usebackq delims=" %%V in (`%PS% "(Get-Content -Raw '%ROOT%\dependencies.lock.json' | ConvertFrom-Json).node.version"`) do set "NODE_VERSION=%%V"
for /f "usebackq delims=" %%V in (`%PS% "(Get-Content -Raw '%ROOT%\dependencies.lock.json' | ConvertFrom-Json).node.files.'win-x64'.sha256"`) do set "NODE_SHA=%%V"
if not defined NODE_VERSION ( echo [FAIL] Could not read dependencies.lock.json. & exit /b 1 )
set "NODE_DIR=%LOCALAPPDATA%\MaterialGitLab\node-v%NODE_VERSION%-win-x64"
set "HAVE="
if exist "%NODE_DIR%\node.exe" if exist "%NODE_DIR%\.sha256" set /p HAVE=<"%NODE_DIR%\.sha256"
if /I "%HAVE%"=="%NODE_SHA%" (
  if "%SILENT_MODE%"=="0" echo [INFO] Node.js %NODE_VERSION% already verified in %NODE_DIR%
) else (
  %PS% "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; $n='node-v%NODE_VERSION%-win-x64'; $t=Join-Path $env:TEMP ('mg-deps-'+[guid]::NewGuid()); New-Item -ItemType Directory -Force $t | Out-Null; $z=Join-Path $t ($n+'.zip'); Invoke-WebRequest -UseBasicParsing -Uri ('https://nodejs.org/dist/v%NODE_VERSION%/'+$n+'.zip') -OutFile $z; $g=(Get-FileHash -Algorithm SHA256 -LiteralPath $z).Hash.ToLowerInvariant(); if ($g -ne '%NODE_SHA%') { throw ('SHA-256 mismatch: expected %NODE_SHA%, got '+$g) }; Expand-Archive -LiteralPath $z -DestinationPath $t -Force; if (Test-Path '%NODE_DIR%') { Remove-Item -Recurse -Force '%NODE_DIR%' }; New-Item -ItemType Directory -Force (Split-Path -Parent '%NODE_DIR%') | Out-Null; Move-Item (Join-Path $t $n) '%NODE_DIR%'; Set-Content -NoNewline -LiteralPath '%NODE_DIR%\.sha256' -Value $g; Remove-Item -Recurse -Force $t"
  if errorlevel 1 ( echo [FAIL] Node.js download or check failed. & exit /b 1 )
  if "%SILENT_MODE%"=="0" echo [INFO] Installed Node.js %NODE_VERSION% to %NODE_DIR%
)
set "PATH=%NODE_DIR%;%PATH%"

echo [PHASE] npm packages
for %%D in ("tools\material-gitlab-deployer" "tools\material-gitlab-instant" "site") do (
  if "%SILENT_MODE%"=="0" echo [INFO] npm ci in %%~D
  pushd "%ROOT%\%%~D" >nul
  if "%SILENT_MODE%"=="1" ( call npm ci --no-audit --no-fund --silent ) else ( call npm ci --no-audit --no-fund )
  if errorlevel 1 ( popd >nul & echo [FAIL] npm ci failed in %%~D. & exit /b 1 )
  popd >nul
)

if "%GITLAB%"=="1" (
  echo [PHASE] GitLab frontend packages
  call corepack enable --install-directory "%NODE_DIR%" yarn >nul 2>&1
  pushd "%ROOT%" >nul
  call yarn install --frozen-lockfile
  if errorlevel 1 ( popd >nul & echo [FAIL] yarn install failed. & exit /b 1 )
  popd >nul
)

echo [OK] Dependencies are ready. Node.js %NODE_VERSION% is at %NODE_DIR%.
exit /b 0
