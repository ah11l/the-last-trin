# Validation Report — THE LAST TRAIN (v1.3.1 Unified)

Date: 2026-12-05

## Merge Provenance
- **Base Project:** `THE_LAST_TRAIN_OFFICIAL_v1.2.zip` (10 `.tscn` scenes, 9 `.wav` audio files, 18 PNG textures/normal maps, `AnimationPlayer`, living chapter zones, 3D ending transformations, fixed GitHub Actions APK/AAB/Windows CI).
- **Merged Improvements from `THE_LAST_TRAIN_UPDATED_v1.2.0.zip`:** Per-archetype skin/iris palettes, layered eyes + timed blinking, nose/lip/chin/collar/pocket/cuff/finger details, scarf & coat-tail secondary sway, chapter-side signboards + floor inlays + debris (with fixed inward-facing rotation and proper `ChapterZone` parenting), strict active-chapter gating, remote distance check, chapter-mismatch resync, and ending guards.
- **Bugs Fixed During Merge:** Removed duplicate `InnerShirt` mesh, fixed backwards signboard `Label3D` rotation (`+PI/2` left / `-PI/2` right), kept all security/RPC sender checks, and ensured blinking/cloth motion never conflicts with `AnimationPlayer`.

## Tests Actually Executed in This Sandbox
- `python3 tests/validate_project.py` — static structure, scene `ext_resource` path check, GDScript syntax/balance/quote checks, PNG & WAV binary validation, asset register completeness, YAML block indentation check, and `bash -n` shell syntax verification across all CI steps.
- Isolated dry-run unit test of `tools/ci_configure_android.py` (editor settings generation & `GITHUB_ENV` output).
- Archive integrity check via `zipfile.ZipFile.testzip()`.

## Tests Added for Godot 4.3 / GitHub Actions (Not Executed in This Sandbox)
Because no `godot` binary is installed in this sandbox, the following tests are **not** marked as executed here; they run automatically inside `.github/workflows/build.yml` upon pushing to GitHub:
- `godot --headless --path . --import` (engine import & GDScript compiler check).
- `godot --headless --path . --script res://tests/run_godot_tests.gd` (runtime verification of all 10 scenes, 27 binary assets, `AnimationPlayer`, active-chapter echo locks, remote validation guards, save/load, late-join sync, and ending guards).
- Exporting Android APK, Android AAB (Gradle), and Windows Desktop artifacts.

## Remaining Items Requiring Real-Device / Manual Verification
- Live 3D playtest in Godot 4.3 (camera framing, clipping, visual polish, frame rate on low-end PC/Android).
- Two-client live ENet UDP `2456` session across LAN and public internet (NAT/port forwarding).
- Physical Android APK/AAB install & touch gameplay test.
- Character models remain detailed procedural Godot rigs (`AnimationPlayer` + tapered/layered meshes), not externally sculpted Blender/Mixamo `.glb` characters.
