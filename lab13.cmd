@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "LAB_USER="
for /f "delims=" %%U in ('wsl.exe -d Ubuntu --exec /usr/bin/id -un') do set "LAB_USER=%%U"
if not defined LAB_USER exit /b 1
if /i "%LAB_USER%"=="root" (
  echo Select an unprivileged default user for Ubuntu first.
  exit /b 1
)
wsl.exe -d Ubuntu --exec /usr/bin/test -c /dev/kvm
if errorlevel 1 (
  wsl.exe -d Ubuntu --exec /bin/bash scripts/lab13.sh %*
) else (
  wsl.exe -d Ubuntu -u root --exec /usr/sbin/runuser -u "%LAB_USER%" -g "%LAB_USER%" -G kvm -- /bin/bash scripts/lab13.sh %*
)
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
