#!/usr/bin/env python3
"""Configure Godot 4.3 Android editor settings and debug/release keystore signing in CI."""
import base64
import os
from pathlib import Path


def main() -> None:
    home = Path.home()
    sdk_dir = os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME") or "/usr/local/lib/android/sdk"
    java_home = os.environ.get("JAVA_HOME", "")
    debug_ks = home / ".android" / "debug.keystore"

    godot_cfg_dir = home / ".config" / "godot"
    godot_cfg_dir.mkdir(parents=True, exist_ok=True)
    settings_path = godot_cfg_dir / "editor_settings-4.3.tres"

    settings_content = (
        '[gd_resource type="EditorSettings" format=3]\n\n'
        "[resource]\n"
        f'export/android/android_sdk_path = "{sdk_dir}"\n'
        f'export/android/java_sdk_path = "{java_home}"\n'
        f'export/android/debug_keystore = "{debug_ks}"\n'
        'export/android/debug_keystore_user = "androiddebugkey"\n'
        'export/android/debug_keystore_pass = "android"\n'
    )
    settings_path.write_text(settings_content, encoding="utf-8")
    print(f"Wrote Godot editor settings to {settings_path}")

    presets_path = Path("export_presets.cfg")
    txt = presets_path.read_text(encoding="utf-8")
    txt = txt.replace('keystore/debug=""', f'keystore/debug="{debug_ks}"')

    ks_b64 = os.environ.get("ANDROID_KEYSTORE_BASE64", "").strip()
    ks_alias = os.environ.get("ANDROID_KEY_ALIAS", "").strip()
    ks_store_pass = os.environ.get("ANDROID_KEYSTORE_PASSWORD", "").strip()
    ks_key_pass = os.environ.get("ANDROID_KEY_PASSWORD", "").strip() or ks_store_pass

    has_release = False
    if ks_b64 and ks_alias and ks_store_pass:
        release_ks = home / ".android" / "release.keystore"
        release_ks.parent.mkdir(parents=True, exist_ok=True)
        release_ks.write_bytes(base64.b64decode(ks_b64))

        txt = txt.replace('keystore/release=""', f'keystore/release="{release_ks}"')
        txt = txt.replace('keystore/release_user=""', f'keystore/release_user="{ks_alias}"')
        txt = txt.replace('keystore/release_password=""', f'keystore/release_password="{ks_key_pass}"')
        has_release = True
        print("Configured release keystore signing in export_presets.cfg")
    else:
        print("No release keystore secrets provided; AAB export will use debug signing.")

    presets_path.write_text(txt, encoding="utf-8")
    print(f"Configured debug keystore path in {presets_path}: {debug_ks}")

    gh_env = os.environ.get("GITHUB_ENV", "")
    if gh_env:
        with open(gh_env, "a", encoding="utf-8") as fh:
            fh.write(f"HAS_RELEASE_KEYSTORE={'true' if has_release else 'false'}\n")


if __name__ == "__main__":
    main()
