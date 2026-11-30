#!/usr/bin/env python3
"""Export and verify a signed Android APK from the Alderfield Farm project."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import tempfile
import zipfile

from package_windows import ENGINE_VERSION, ROOT


PACKAGE = "com.eightbittrade.alderfieldfarm"
TEMPLATE = "android_release.apk"
BUILD_TOOLS = "36.0.0"
RELEASE_ENV = "GODOT_ANDROID_KEYSTORE_RELEASE_"


def export_settings(path, sdk, java):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        + f'export/android/android_sdk_path = {json.dumps(sdk.as_posix())}\n'
        + f'export/android/java_sdk_path = {json.dumps(java.as_posix())}\n'
        + 'export/android/shutdown_adb_on_exit = false\n',
        encoding="utf-8",
    )


def configure_project(project, version, abi):
    build = [int(part) for part in version.split(".")]
    if len(build) != 3 or any(part < 0 or part >= 1000 for part in build):
        raise ValueError("VERSION must contain three numeric components below 1000.")
    code = build[0] * 1_000_000 + build[1] * 1_000 + build[2]
    preset = project / "export_presets.cfg"
    common, android = preset.read_text(encoding="utf-8").split("[preset.1.options]", maxsplit=1)
    desktop, android_header = common.split("[preset.1]", maxsplit=1)
    # Exporting an APK does not require the editor's device-polling thread.
    common = desktop + "[preset.1]" + android_header.replace("runnable=true", "runnable=false")
    android = re.sub(r"(?m)^version/code=.*$", f"version/code={code}", android)
    android = re.sub(r'(?m)^version/name=.*$', f'version/name="{version}"', android)
    if abi == "x86_64":
        android = android.replace("architectures/arm64-v8a=true", "architectures/arm64-v8a=false")
        android = android.replace("architectures/x86_64=false", "architectures/x86_64=true")
    preset.write_text(common + "[preset.1.options]" + android, encoding="utf-8")


def set_signing_environment(env, java, temp, test_key):
    if test_key:
        env[RELEASE_ENV + "PATH"] = str(temp / "emulator.p12")
        env[RELEASE_ENV + "USER"] = "alderfield-test"
        env[RELEASE_ENV + "PASSWORD"] = secrets.token_hex(24)
        subprocess.run([
            str(java / "bin/keytool"), "-genkeypair", "-storetype", "PKCS12",
            "-keystore", env[RELEASE_ENV + "PATH"],
            "-storepass:env", RELEASE_ENV + "PASSWORD",
            "-alias", env[RELEASE_ENV + "USER"], "-keyalg", "RSA", "-keysize", "2048",
            "-validity", "365", "-dname", "CN=Alderfield Farm Test",
        ], env=env, check=True)
    elif not all(env.get(RELEASE_ENV + key) for key in ("PATH", "USER", "PASSWORD")):
        raise SystemExit("Set the Godot Android release keystore path, alias, and password environment variables.")
    if not Path(env[RELEASE_ENV + "PATH"]).is_file():
        raise SystemExit("The configured signing keystore does not exist.")


def verify(apk, sdk, env, abi, version):
    tools = sdk / "build-tools" / BUILD_TOOLS
    subprocess.run([str(tools / "apksigner"), "verify", "--verbose", "--print-certs", str(apk)], env=env, check=True)
    subprocess.run([str(tools / "zipalign"), "-c", "-P", "16", "4", str(apk)], check=True)
    badging = subprocess.check_output([str(tools / "aapt"), "dump", "badging", str(apk)], text=True)
    if f"name='{PACKAGE}'" not in badging or f"versionName='{version}'" not in badging:
        raise RuntimeError("APK package name or version did not match the project.")
    if f"native-code: '{abi}'" not in badging or "'android.permission.INTERNET'" in badging:
        raise RuntimeError("APK architecture or offline permissions did not match the preset.")
    with zipfile.ZipFile(apk) as archive:
        required = {
            "assets/game-data/catalog.json", "assets/game-data/starter.json", "assets/VERSION",
            "assets/third-party/Godot-LICENSE.txt", "assets/third-party/Godot-COPYRIGHT.txt",
        }
        if archive.testzip() is not None or not required.issubset(archive.namelist()):
            raise RuntimeError("APK game data, license notices, or ZIP checks failed.")
    print("\n".join(line for line in badging.splitlines() if line.startswith(("package:", "sdkVersion:", "targetSdkVersion:", "launchable-activity:", "native-code:", "uses-permission:"))))


def build(args):
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    engine = subprocess.check_output([args.godot, "--version"], text=True).strip()
    if not engine.startswith(ENGINE_VERSION):
        raise SystemExit(f"Use Godot {ENGINE_VERSION}. Found {engine}.")
    output = args.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="alderfield-android-") as directory:
        temp = Path(directory)
        project = temp / "game"
        shutil.copytree(ROOT, project, ignore=shutil.ignore_patterns(".git", ".godot", "dist", "docs", ".github", "tools", "tests", "__pycache__"))
        configure_project(project, version, args.abi)
        if args.test_key:
            shutil.copy2(ROOT / "tests/android_probe.gd", project / "android_probe.gd")
            with (project / "project.godot").open("a", encoding="utf-8") as settings_file:
                settings_file.write('\n[autoload]\n\nAndroidProbe="*res://android_probe.gd"\n')
        env = dict(os.environ, JAVA_HOME=str(args.java), XDG_CONFIG_HOME=str(temp / "config"), XDG_DATA_HOME=str(temp / "data"))
        subprocess.run([args.godot, "--headless", "--editor", "--path", str(project), "--import"], env=env, check=True)
        settings = temp / "config/godot/editor_settings-4.7.tres"
        export_settings(settings, args.sdk, args.java)
        template = temp / "data/godot/export_templates" / ENGINE_VERSION / TEMPLATE
        template.parent.mkdir(parents=True)
        shutil.copy2(args.template, template)
        set_signing_environment(env, args.java, temp, args.test_key)
        staged = temp / output.name
        subprocess.run([args.godot, "--headless", "--path", str(project), "--export-release", "Android", str(staged)], env=env, check=True)
        verify(staged, args.sdk, env, args.abi, version)
        shutil.copy2(staged, output)
    with output.open("rb") as artifact:
        checksum = hashlib.file_digest(artifact, "sha256").hexdigest()
    output.with_suffix(".sha256").write_text(f"{checksum}  {output.name}\n", encoding="utf-8")
    print(f"{output} ({output.stat().st_size:,} bytes)\nSHA-256 {checksum}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--template", type=Path, required=True)
    parser.add_argument("--sdk", type=lambda value: Path(value).resolve(), default=os.environ.get("ANDROID_HOME"))
    parser.add_argument("--java", type=lambda value: Path(value).resolve(), default=os.environ.get("JAVA_HOME"))
    parser.add_argument("--abi", choices=("arm64-v8a", "x86_64"), default="arm64-v8a")
    parser.add_argument("--test-key", action="store_true", help="Use an ephemeral signing key for testing.")
    parser.add_argument("--output", type=Path, default=ROOT / "dist/Alderfield-Farm-Android.apk")
    args = parser.parse_args()
    if not args.sdk or not args.java:
        parser.error("Set --sdk and --java or ANDROID_HOME and JAVA_HOME.")
    build(args)


if __name__ == "__main__":
    main()
