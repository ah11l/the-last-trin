#!/usr/bin/env python3
"""Static, binary asset, scene reference, YAML, and shell checks for THE LAST TRAIN v1.3.1.
Note: Static checks do NOT replace Godot engine import, GDScript runtime tests, or live playtesting."""
from pathlib import Path
import re
import subprocess
import sys
import wave

ROOT = Path(__file__).resolve().parents[1]
errors = []
checks = []


def check(condition: bool, message: str) -> None:
    (checks if condition else errors).append(message)


# 1. Core project, test & CI files
for rel in [
    "project.godot",
    "icon.svg",
    "export_presets.cfg",
    ".gitignore",
    ".github/workflows/build.yml",
    "tools/ci_configure_android.py",
    "tools/generate_textures.py",
    "tools/generate_audio.py",
    "tests/run_godot_tests.gd",
    "GEMINI_MASTER_PROMPT.md",
    "RUN_AND_VERIFY_GUIDE.md",
    "docs/STORY_BIBLE.md",
    "docs/ASSET_REGISTER.csv",
    "docs/VALIDATION_REPORT.md",
]:
    check((ROOT / rel).is_file(), f"{rel} exists")

project = (ROOT / "project.godot").read_text(encoding="utf-8")
check('run/main_scene="res://scenes/main.tscn"' in project, "main scene configured in project.godot")
check('config/icon="res://icon.svg"' in project, "icon.svg configured in project.godot")
check("import_etc2_astc=true" in project and "import_s3tc_bptc=true" in project, "ETC2/ASTC and S3TC/BPTC texture compression enabled")
check('move_right={"deadzone": 0.2, "events": [Object(InputEventKey,"physical_keycode":68), Object(InputEventKey,"physical_keycode":4194321)]}' in project, "input action serialization closed correctly")

# 2. All 10 .tscn scenes & ext_resource path resolution
expected_scenes = [
    "scenes/main.tscn",
    "scenes/player.tscn",
    "scenes/interactable.tscn",
    "scenes/chapters/ch01_platform_zero.tscn",
    "scenes/chapters/ch02_carriage_of_names.tscn",
    "scenes/chapters/ch03_moving_forest.tscn",
    "scenes/chapters/ch04_drowned_station.tscn",
    "scenes/chapters/ch05_clockwork_city.tscn",
    "scenes/chapters/ch06_last_passenger.tscn",
    "scenes/chapters/ch07_beyond_terminus.tscn",
]
for rel in expected_scenes:
    p = ROOT / rel
    check(p.is_file(), f"scene {rel} exists")
    if p.is_file():
        txt = p.read_text(encoding="utf-8")
        check("[gd_scene " in txt and "format=3" in txt, f"{rel}: valid Godot 4 format=3 header")
        refs = re.findall(r'path="res://([^"]+)"', txt)
        missing = [r for r in refs if not (ROOT / r).is_file()]
        check(len(missing) == 0, f"{rel}: all {len(refs)} ext_resource paths exist on disk")

# 3. All GDScript files (9 in scripts/ + 1 Godot headless test script in tests/)
gd_paths = sorted(list((ROOT / "scripts").rglob("*.gd")) + [ROOT / "tests/run_godot_tests.gd"])
check(len(gd_paths) == 10, f"all ten GDScript files are present (found {len(gd_paths)})")
for path in gd_paths:
    rel = path.relative_to(ROOT)
    text = path.read_text(encoding="utf-8")
    check(text.startswith("extends "), f"{rel}: begins with extends")
    check("\x00" not in text, f"{rel}: no NUL bytes")
    check(text.count("(") == text.count(")"), f"{rel}: balanced parentheses")
    check(text.count("[") == text.count("]"), f"{rel}: balanced brackets")
    check(text.count("{") == text.count("}"), f"{rel}: balanced braces")
    check("var sign " not in text and "var sign:=" not in text, f"{rel}: does not shadow built-in sign()")
    check("func _noop" not in text, f"{rel}: contains no dummy _noop callbacks")
    bad_quotes = [i for i, l in enumerate(text.splitlines(), 1) if (l.count('"') - l.count('\\"')) % 2 != 0]
    check(len(bad_quotes) == 0, f"{rel}: balanced double quotes on every line")

# 4. Story, 22 collectibles, active-chapter gating & Final Signal / ending guards
story = (ROOT / "scripts/story_manager.gd").read_text(encoding="utf-8")
check(story.count('{"title":') == 7, "seven chapter definitions exist")
check("DISCOVERY_TO_CHAPTER" in story and "required_chapter != chapter_index" in story, "strict active-chapter discovery gating exists in StoryManager")
check("func choose_ending(ending_id: String) -> bool:" in story and "if not is_final_ready():" in story, "StoryManager guards ending selection behind is_final_ready()")
check('"free"' in story and '"loop"' in story and '"takeover"' in story, "three ending IDs exist")

env = (ROOT / "scripts/environment_builder.gd").read_text(encoding="utf-8")
m_place = re.search(r"var placements := \[(.*?)\n\s*\]", env, re.DOTALL)
m_lines = re.search(r"var lines := \[(.*?)\n\s*\]", env, re.DOTALL)
placements_count = m_place.group(1).count("Vector3(") if m_place else 0
lines_count = len(re.findall(r'^\s*"', m_lines.group(1), re.MULTILINE)) if m_lines else 0
targets = [int(value) for value in re.findall(r'"target":(\d+)', story)]
check(placements_count == 22, "22 collectible locations exist")
check(lines_count == 22, "22 authored memory texts exist")
check(sum(targets) == placements_count, "chapter objective total matches collectible count (22)")
check("apply_ending_world_state" in env, "3D world ending transformation exists")
check("_build_story_dressing" in env and "ChapterSignText_" in env and "ChapterSignalInlay_" in env and "ChapterDebris_" in env, "merged chapter story dressing exists")
check("sign_label.rotation.y = PI / 2.0 if side < 0.0 else -PI / 2.0" in env, "chapter signboards face inward toward the player")

if m_place:
    z_vals = [float(z) for z in re.findall(r"Vector3\([^,]+,[^,]+,\s*([-0-9.]+)\)", m_place.group(1))]
    zone_bounds = [
        (0, 3, -6.0, 26.0),
        (3, 7, -36.0, -6.0),
        (7, 10, -66.0, -36.0),
        (10, 14, -96.0, -66.0),
        (14, 17, -126.0, -96.0),
        (17, 21, -156.0, -126.0),
        (21, 22, -182.0, -156.0),
    ]
    aligned = len(z_vals) == 22 and all(lo <= z <= hi for s, e, lo, hi in zone_bounds for z in z_vals[s:e])
    check(aligned, "all 22 collectibles align inside their respective chapter Z-zones")

# 5. Binary assets (18 PNGs + 9 WAVs) & ASSET_REGISTER.csv
asset_reg = (ROOT / "docs/ASSET_REGISTER.csv").read_text(encoding="utf-8")
pngs = sorted((ROOT / "assets/generated").glob("*.png"))
check(len(pngs) == 18, f"18 generated PNG textures/normal maps exist (found {len(pngs)})")
check(all(p.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n" for p in pngs), "all 18 PNG files have valid PNG magic headers")
check(all(p.name in asset_reg for p in pngs), "all 18 PNG files tracked in ASSET_REGISTER.csv")

wavs = sorted((ROOT / "assets/audio").glob("*.wav"))
check(len(wavs) == 9, f"9 WAV audio assets exist (found {len(wavs)})")
valid_wavs = True
for wp in wavs:
    try:
        with wave.open(str(wp), "rb") as wf:
            if wf.getnframes() <= 0 or wf.getsampwidth() != 2:
                valid_wavs = False
    except Exception:
        valid_wavs = False
check(valid_wavs, "all 9 WAV files are valid non-empty 16-bit PCM audio")
check(all(p.name in asset_reg for p in wavs), "all 9 WAV files tracked in ASSET_REGISTER.csv")
check(all(rel in asset_reg for rel in expected_scenes), "all 10 .tscn scenes tracked in ASSET_REGISTER.csv")

# 6. Merged Player rig, AnimationPlayer, facial detail, blinking & cloth secondary motion
player = (ROOT / "scripts/player_controller.gd").read_text(encoding="utf-8")
check("AnimationPlayer" in player and "AnimationLibrary" in player, "real AnimationPlayer & AnimationLibrary exist in player_controller.gd")
check(player.count('"InnerShirt"') == 1, "no duplicate InnerShirt in player_controller.gd")
for feat in ["Iris_", "EyeGlint_", "LowerLid_", "NoseBridge", "UpperLip", "ChinHighlight", "CollarLeft", "PocketFlap", "CuffButton", "Finger_", "blink_timer", "scarf_tail", "coat_tail", "footstep_triggered"]:
    check(feat in player, f"merged character feature '{feat}' exists")

# 7. Main & Network security + active-chapter visual locks + configurable remote distance
main = (ROOT / "scripts/main.gd").read_text(encoding="utf-8")
check("@export var max_remote_interact_distance" in main and "func validate_remote_discovery_request" in main, "configurable remote interact distance and validation helper exist")
check("_refresh_echo_locks" in main and "apply_synced_state" in main, "all-chapter visual echo locks and late-join sync helper exist")
check('rpc_id(sender, "_sync_full_state"' in main, "host resyncs client state on chapter mismatch")
check("multiplayer.get_remote_sender_id() != 1" in main, "client authority RPCs reject spoofed non-host senders")

net = (ROOT / "scripts/network_manager.gd").read_text(encoding="utf-8")
check('rpc_id(1, "_receive_state"' in net and 'rpc_id(1, "_receive_interact_pulse"' in net, "clients transmit state/interact directly to host via rpc_id(1)")

# 8. Export presets & GitHub Actions workflow YAML + bash -n + Godot headless test gate
presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
check('config/version="1.3.1"' in project, "project.godot version is 1.3.1")
check('name="Android APK"' in presets and presets.count('version/name="1.3.1"') == 2 and presets.count("version/code=4") == 2, "Android APK and AAB presets aligned to v1.3.1 (code 4)")
check('application/file_version="1.3.1.0"' in presets and 'application/product_version="1.3.1.0"' in presets, "Windows Desktop preset aligned to v1.3.1.0")
check("v1.3.1" in (ROOT / "README.md").read_text(encoding="utf-8") and "v1.3.1" in (ROOT / "CHANGELOG.md").read_text(encoding="utf-8") and "v1.3.1" in (ROOT / "RUN_AND_VERIFY_GUIDE.md").read_text(encoding="utf-8") and "v1.3.1" in (ROOT / "docs/VALIDATION_REPORT.md").read_text(encoding="utf-8"), "documentation version headers aligned to v1.3.1")
check('name="Android AAB"' in presets and "gradle_build/use_gradle_build=true" in presets and "gradle_build/export_format=1" in presets, "Android AAB Gradle preset configured")
check('name="Windows Desktop"' in presets and 'export_path="builds/windows/THE_LAST_TRAIN.exe"' in presets, "Windows Desktop preset configured")

wf_text = (ROOT / ".github/workflows/build.yml").read_text(encoding="utf-8")
check("\t" not in wf_text, "build.yml contains zero tab characters")
check("res://tests/run_godot_tests.gd" in wf_text, "build.yml executes Godot headless runtime test suite before exporting")
wf_lines = wf_text.splitlines()
in_block = False
block_indent = 0
yaml_block_ok = True
bash_blocks = []
current_bash = []
for line in wf_lines:
    stripped = line.lstrip()
    indent = len(line) - len(stripped)
    if in_block:
        if stripped == "":
            current_bash.append("")
            continue
        if indent > block_indent:
            current_bash.append(line[block_indent + 2:])
            continue
        if stripped.startswith("- ") or ":" in stripped:
            bash_blocks.append("\n".join(current_bash))
            current_bash = []
            in_block = False
        else:
            yaml_block_ok = False
            in_block = False
    if stripped == "run: |":
        in_block = True
        block_indent = indent
        current_bash = []
if in_block and current_bash:
    bash_blocks.append("\n".join(current_bash))

check(yaml_block_ok and len(bash_blocks) >= 6, f"build.yml YAML block indentation valid across {len(bash_blocks)} shell steps")
bash_syntax_ok = True
for bi, script_text in enumerate(bash_blocks):
    r = subprocess.run(["bash", "-n"], input=script_text, text=True, capture_output=True)
    if r.returncode != 0:
        bash_syntax_ok = False
        errors.append(f"build.yml shell block #{bi+1} failed bash -n: {r.stderr.strip()}")
check(bash_syntax_ok, f"all {len(bash_blocks)} shell blocks in build.yml pass bash -n syntax check")

for py_tool in sorted((ROOT / "tools").glob("*.py")):
    r = subprocess.run([sys.executable, "-m", "py_compile", str(py_tool)], capture_output=True, text=True)
    check(r.returncode == 0, f"{py_tool.relative_to(ROOT)} compiles cleanly")

for item in checks:
    print(f"PASS: {item}")
for item in errors:
    print(f"FAIL: {item}")
print(f"\nStatic & Asset Checks: {len(checks)} passed, {len(errors)} failed")
if errors:
    sys.exit(1)
print("NOTE: Static checks do NOT replace Godot engine import, GDScript runtime tests, or live playtesting.")
