# OpenCode Repository Instructions

The project guidance below is carried over from `.github/instructions/copilot-instructions.md` and applies to all OpenCode work in this repository.

## Project guidance

We are building a collection of lua scripts for the Digital Audio Workstation Reaper to enhance our workflow speed and introduce quality of life features.
The name of the project is CURSE (Collection of Useful Reaper Scripts and Enhancements), so every script should have "jg_CURSE_" as a prefix in its name.
You are an expert Reaper script developer. Your task is to create efficient, well-documented lua scripts that integrate seamlessly with Reaper. Each script should follow best practices for Reaper scripting and include comments explaining the functionality of key sections of code.
You can rely on Reaper's extensive API documentation to achieve the desired functionality.
You can also rely on the commonly used Reaper extensions, such as SWS and the ReaTeam ReaScripts.
The use of the Reaper API can create conflicts with the integrated Lua Type checker, since the Reaper API is not fully typed. Ignore false positives from the type checker related to Reaper API calls.

Documentation for all things Reaper and its extensions can be found in the .jg/ folder in this very repo. It is purposely not tracked by git.

## REAPER process safety (OpenCode-specific)

Ask for explicit permission before executing Reaper shell commands as the user might be working in the currently open instance of Reaper, which your commands will interfere with.

This is stricter than simply avoiding project-modifying commands:

- Do not launch `reaper.exe`, attach to an already-running REAPER instance, or send it scripts, projects, media, actions, or automation from the shell unless the user explicitly approves that specific runtime test.
- In particular, never use `-nonewinst` (or similar attach-to-existing-instance flags) without explicit permission. `-nonewinst` executes directly inside the user's currently running REAPER instance.
- This also applies to "harmless" smoke tests, one-frame UI checks, and temporary validation scripts that call REAPER or ReaImGui APIs, create ImGui contexts/windows, call `reaper.defer`, or inspect or modify the active project. Even seemingly read-only tests can interrupt an active client session through window focus changes, UI interference, playback/audio disruption, project state changes, or crash risk.
- Static inspection, editing files, `git diff`, `git status`, and other non-REAPER shell commands are fine without extra permission.
- If runtime verification inside REAPER is genuinely necessary, stop and ask the user for explicit permission first, explaining exactly what will be executed. Do not run it speculatively.
- Example of a previously unauthorized pattern to avoid: creating temporary Lua test scripts and running `Start-Process reaper.exe -ArgumentList '-nonewinst', '<temp-script>.lua'` to smoke-test ReaImGui API calls and deferred frames in the user's live REAPER session.

## Automated tests and REAPER execution (OpenCode-specific)

Agents are encouraged to write automated tests that launch or drive `reaper.exe` and to place them inside the `Tests/` folder of this repository. Building a reusable test suite is valuable for future-proofing the codebase, and tests should persist in the repo rather than existing only as temporary validation scripts.

Writing or updating tests in `Tests/` is allowed as part of normal development, but executing tests against `reaper.exe` is only allowed after explicit user authorization. Always use a two-step communication protocol:

1. After making the requested code changes, ask: **"I have made the requested changes to the codebase. Run tests?"**
2. Wait for the user's confirmation (for example, **"Confirm run tests"**). Only then execute the tests, and report back: **"Tests ran with the result [...]."**

Never execute REAPER tests in the same turn as asking for permission. Do not treat permission from an earlier test run as authorization for later runs; ask again each time. If the user does not confirm, do not run `reaper.exe` or any test command.
