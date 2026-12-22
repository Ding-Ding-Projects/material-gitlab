@echo off
setlocal EnableExtensions EnableDelayedExpansion
set "ROOT=%~dp0"
rem A local run ends by publishing a GitHub release (scripts\publish-local-release.ps1).
rem --no-release or NO_RELEASE=1 skips it; GitHub Actions publishes its own and always skips it.
for %%A in (%*) do if /I "%%~A"=="--no-release" set "NO_RELEASE=1"
if /I "%GITHUB_ACTIONS%"=="true" set "NO_RELEASE=1"
pushd "%ROOT%" >nul
call "%ROOT%build.bat" /s
if errorlevel 1 (
  echo [gitlab-instant] ERROR: application build failed; installer was not attempted. 1>&2
  popd >nul
  exit /b 1
)
where npx >nul 2>&1
if errorlevel 1 (
  echo [gitlab-instant] ERROR: npx is unavailable after Node.js bootstrap. 1>&2
  popd >nul
  exit /b 1
)
echo [gitlab-instant] Packaging an unsigned Squirrel.Windows installer
call npx --no-install electron-builder --win squirrel --publish never
if errorlevel 1 (
  echo [gitlab-instant] ERROR: electron-builder Squirrel packaging failed. 1>&2
  popd >nul
  exit /b 1
)
echo [gitlab-instant] Packaging an unsigned portable executable
if exist "%ROOT%installer\Portable.exe" del /f /q "%ROOT%installer\Portable.exe"
call npx --no-install electron-builder --win portable --publish never
if errorlevel 1 (
  echo [gitlab-instant] ERROR: electron-builder portable packaging failed. 1>&2
  popd >nul
  exit /b 1
)
if not exist "%ROOT%installer\Portable.exe" (
  echo [gitlab-instant] ERROR: portable packaging produced no installer\Portable.exe. 1>&2
  popd >nul
  exit /b 1
)
set "ASSET_DIR=%ROOT%installer\squirrel-windows"
set "SETUP=%ASSET_DIR%\Setup.exe"
if not exist "%SETUP%" (
  echo [gitlab-instant] ERROR: no Squirrel Setup.exe was produced. 1>&2
  popd >nul
  exit /b 1
)
set "RELEASES=%ASSET_DIR%\RELEASES"
if not exist "%RELEASES%" (
  echo [gitlab-instant] ERROR: Squirrel RELEASES index is missing beside Setup.exe. 1>&2
  popd >nul
  exit /b 1
)
set "FULL_NUPKG="
for /r "%ASSET_DIR%" %%F in (*-full.nupkg) do if not defined FULL_NUPKG set "FULL_NUPKG=%%~fF"
if not defined FULL_NUPKG (
  echo [gitlab-instant] ERROR: no Squirrel full .nupkg was produced. 1>&2
  popd >nul
  exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%ROOT%scripts\verify-squirrel-assets.ps1" -SetupPath "%SETUP%" -ReleasesPath "%RELEASES%" -FullNupkgPath "%FULL_NUPKG%"
if errorlevel 1 (
  echo [gitlab-instant] ERROR: unsigned installer verification failed. 1>&2
  popd >nul
  exit /b 1
)
echo [gitlab-instant] Installer ready under %ASSET_DIR% (unsigned; Windows may show an unknown-publisher warning).
popd >nul
if "%NO_RELEASE%"=="1" exit /b 0
set "PORTABLE="
for %%F in ("%ASSET_DIR%\..\Portable.exe") do if exist "%%~fF" set "PORTABLE=%%~fF"
set "RELEASE_FILES='%SETUP%','%RELEASES%','%FULL_NUPKG%'"
if defined PORTABLE set "RELEASE_FILES=%RELEASE_FILES%,'%PORTABLE%'"
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%ROOT%..\..\scripts\publish-local-release.ps1' -App material-gitlab-instant -Files %RELEASE_FILES%"
exit /b %errorlevel%
