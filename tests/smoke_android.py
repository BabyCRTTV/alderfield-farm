"""Play the emulator APK and check narrow, unfolded, and tablet layouts."""
import json
from pathlib import Path
import subprocess
import sys
import time


PACKAGE = "com.eightbittrade.alderfieldfarm"
PREFIX = "ALDERFIELD_ANDROID_CHECK "


def adb(*args, binary=False, timeout=45):
    result = subprocess.run(["adb", *map(str, args)], capture_output=True, check=True, timeout=timeout)
    return result.stdout if binary else result.stdout.decode(errors="replace").strip()


def report_when(predicate, title, timeout=30):
    stop = time.monotonic() + timeout
    last = {}
    while time.monotonic() < stop:
        log = adb("logcat", "-d", "-s", "godot")
        for line in reversed(log.splitlines()):
            if PREFIX in line:
                last = json.loads(line.split(PREFIX, 1)[1])
                if predicate(last):
                    print(f"PASS {title}", flush=True)
                    return last
                break
        time.sleep(.5)
    raise RuntimeError(f"{title}: last Android layout was {last}")


def screenshot(name, folder):
    (folder / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p", binary=True))


def tap(point):
    adb("shell", "input", "tap", *point)


def resize(width, height):
    adb("shell", "wm", "size", f"{width}x{height}")
    return report_when(
        lambda state: abs(state["width"] - width) <= 48 and abs(state["height"] - height) <= 100,
        f"Android framebuffer adjusted to {width}×{height}",
    )


def launch(activity):
    adb("shell", "am", "start", "-W", "-n", activity)


def main():
    apk, target = Path(sys.argv[1]), Path(sys.argv[2])
    target.mkdir(parents=True, exist_ok=True)
    try:
        adb("shell", "wm", "size", "1080x2340")
        adb("shell", "wm", "density", "420")
        adb("shell", "cmd", "window", "user-rotation", "lock", "0")
        adb("shell", "settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
        adb("shell", "svc", "wifi", "disable")
        adb("shell", "svc", "data", "disable")
        adb("install", apk)
        activity = adb("shell", "cmd", "package", "resolve-activity", "--brief", PACKAGE).splitlines()[-1]
        adb("logcat", "-c")
        launch(activity)
        phone = report_when(lambda d: d["compact"] and not d["offscreen"] and d["panel"] == "", "cover screen loads offline")
        screenshot("cover", target)
        tap(phone["controls"]["Harvest"])
        gather = report_when(lambda d: d["tool"] == "gather", "touch selected Harvest")
        tap(gather["farm_point"])
        report_when(lambda d: d["saved_harvested"] >= 1, "touch harvested a crop and autosave wrote it")
        adb("shell", "input", "keyevent", "KEYCODE_HOME")
        adb("shell", "am", "force-stop", PACKAGE)
        adb("logcat", "-c")
        launch(activity)
        report_when(lambda d: d["saved_harvested"] >= 1, "harvest survived Android relaunch")
        for width, height, label in [
            (1776, 1512, "unfolded"),
            (1920, 1200, "tablet-landscape"),
            (1200, 1920, "tablet-portrait"),
            (2340, 1080, "cover-landscape"),
        ]:
            resize(width, height)
            layout = report_when(
                lambda d: not d["offscreen"] and d["saved_harvested"] >= 1,
                f"{label} keeps controls and farm progress",
            )
            screenshot(label, target)
            tap(layout["controls"]["Settings"])
            report_when(lambda d: d["panel"] == "settings", f"touch opened Settings on {label}")
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
            report_when(lambda d: d["panel"] == "", f"Android Back closed Settings on {label}")
    finally:
        (target / "android.log").write_text(adb("logcat", "-d", "-s", "godot", "AndroidRuntime") + "\n")


if __name__ == "__main__":
    main()
