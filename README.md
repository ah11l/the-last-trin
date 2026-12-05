# THE LAST TRAIN (v1.3.1 Unified) — Godot 4.3 Project

A 7-chapter cooperative atmospheric mystery adventure aboard a night train outside time, combining modular Godot 4.3 `.tscn` scenes, original procedural 3D environments, an `AnimationPlayer`-driven explorer rig with blinking and cloth motion, 18 textures/normal maps, 9 original `.wav` audio files, headless Godot tests, and automated GitHub Actions builds (Android APK, Android AAB via Gradle, and Windows Desktop).

## Build on GitHub Actions
Push the contents of `THE_LAST_TRAIN/` directly to your GitHub repository root (`project.godot`, `export_presets.cfg`, `.github/workflows/build.yml`). On push or manual trigger, GitHub Actions will:
1. Run `python3 tests/validate_project.py`
2. Import the project in Godot 4.3 and fail on any GDScript parse error
3. Run `godot --headless --path . --script res://tests/run_godot_tests.gd` (verifying all 10 scenes, assets, locks, saves, endings, and RPC handlers)
4. Export `THE_LAST_TRAIN-Android-APK`, `THE_LAST_TRAIN-Android-AAB`, `THE_LAST_TRAIN-Windows`, and build/test logs
