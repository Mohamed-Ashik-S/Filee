# Claude Code in this folder

This folder is the **Filee offline phone app in Flutter** (branch `android-offline`), not the hackathon web app that `../CLAUDE.md` describes.

- Read [handoff.md](handoff.md) first: current state, layout, rules, build steps, next steps.
- The plan is [../offline-android-plan.md](../offline-android-plan.md). Stack: Flutter + llama.cpp.
- Form skills are written once in `../public/forms/`. `assets/forms/` is a generated copy: never edit it, run `dart run tool/sync_forms.dart`.
- Import Material from `package:material_ui/material_ui.dart`, not `package:flutter/material.dart` (deprecated since Flutter 3.47).
