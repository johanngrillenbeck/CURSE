# CURSE Tests

Reusable tests live here. They are ReaScript Lua files that must be executed
inside REAPER's Lua runtime.

## Running tests

Per `AGENTS.md`, **do not execute tests against `reaper.exe` without explicit
user permission**. The expected flow is:

1. Agent: `I have made the requested changes to the codebase. Run tests?`
2. User: `Confirm run tests`
3. Agent runs the tests and reports: `Tests ran with the result [...]`

Example command once authorized:

```powershell
Start-Process -FilePath 'C:\Program Files\REAPER (x64)\reaper.exe' `
  -ArgumentList '-nonewinst', "$PWD\Tests\route_tracks_test.lua"
```

`route_tracks_test.lua` replaces the global `reaper` table with a mock before
loading the scripts under test, so it does not modify the active REAPER
project. It writes its summary to:

```text
%TEMP%\jg_CURSE_route_tracks_test_result.txt
```
