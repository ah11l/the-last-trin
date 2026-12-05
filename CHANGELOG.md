# Changelog — THE LAST TRAIN (v1.3.1 — Unified Official Build)

## v1.3.1 — Headless Cleanup & Version Synchronization
- Synchronized project version metadata across `project.godot` (`1.3.1`), `export_presets.cfg` (`version/code=4`, `version/name="1.3.1"`, Windows `1.3.1.0`), documentation, and archive naming.
- Prevented potential orphan-node warning in `scripts/interactable.gd` by freeing unused unparented `accent_node` immediately with `free()`.
- Improved Godot 4.3 headless script safety in `tests/run_godot_tests.gd` (`Variant` dynamic world reference + `root.remove_child()` before `free()`).
- Added automated cross-file version consistency checks in `tests/validate_project.py`.

## v1.3.0 — Unified Merge (Base: Official v1.2 + Cherry-Picked Enhancements)
- **Preserved Complete v1.2 Foundation:** Retained all 10 modular `.tscn` scenes (7 chapter zones + main + player + interactable), 9 real `.wav` audio assets, 18 procedural PNG textures/normal maps, `AnimationPlayer` (`RigAnimator`) with 4 blended clips, stone/water footsteps, living chapter animations, 3D ending world transformations, direct `rpc_id(1)` networking, and GitHub Actions APK/AAB/Windows pipeline.
- **Character Upgrades Merged & Fixed (`scripts/player_controller.gd`):**
  - Added per-archetype skin and iris palettes across Archivist, Timekeeper, Signalman, and Chronicler.
  - Added layered eye anatomy (sclera, colored iris, pupil, specular glint, lower lid), nose bridge, upper lip, chin highlight, coat collar, pocket flap/stitch, cuff buttons, and 3 finger shapes per hand — **without** the duplicate `InnerShirt` bug.
  - Added natural timed blinking and secondary cloth sway on `ScarfTail` and `CoatTailBack` without conflicting with `AnimationPlayer` tracks.
- **Environment Dressing Merged & Fixed (`scripts/environment_builder.gd`):**
  - Added 7 chapter-side signboards, chapter-colored edge accents, embedded floor signal inlay rings, and scattered non-obstructing debris parented inside each chapter's dedicated `ChapterZone` scene.
  - Fixed signboard text orientation (`+PI/2` on left, `-PI/2` on right) so every signboard faces inward toward the player.
- **Progression, Visual Echo Locks & Security (`scripts/story_manager.gd`, `scripts/main.gd`):**
  - Enforced strict active-chapter discovery gating (`echo.chapter_index == story.chapter_index`) locally and on the host.
  - Extended visual sealed/locked styling to **all** uncollected echoes outside the active chapter, automatically unlocking them when their chapter activates or when synced on late join.
  - Added configurable `@export var max_remote_interact_distance := 5.6` and `validate_remote_discovery_request()`, automatic host-to-client `_sync_full_state` resync on chapter mismatch, and strict ending readiness + ID validation locally and on RPCs.
- **Real Godot Headless Test Suite (`tests/run_godot_tests.gd`) + CI Gate:**
  - Added an automated Godot 4.3 `SceneTree` test suite verifying all 10 scenes, 18 textures, 9 audio streams, `AnimationPlayer` clips, eye/cloth rig parts, single `InnerShirt`, inward signboards, chapter lock progression, remote distance/chapter guards, late-join sync, save/load sanitization, ending guards, and RPC handlers.
  - Wired `.github/workflows/build.yml` to run `run_godot_tests.gd` in Godot 4.3 **before** exporting Android APK, Android AAB (Gradle), and Windows Desktop builds.
