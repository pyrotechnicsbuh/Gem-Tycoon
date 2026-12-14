@echo off
setlocal
set "runtime="
set "pointer=%USERPROFILE%\.cache\codex-runtimes\codex-primary-runtime\selected-framework"
if exist "%pointer%" set /p runtime=<"%pointer%"
set "exe=%runtime%\dependencies\node\bin\node.exe"
if not exist "%exe%" set "exe=node"
if /i "%~1"=="simulate" goto simulate
"%exe%" "%~dp0tests\check.cjs"
exit /b %errorlevel%
:simulate
"%exe%" "%~dp0simulations\economy.cjs" %2 %3
exit /b %errorlevel%
