# Alderfield Farm

A free, single-player isometric farming game for Windows and Android. Tend rows of crops, collect goods from the orchard and livestock, and sell your harvest to expand the farm. The farm uses its own illustrated sprites and natural-looking animals. Everything takes place offline, with no human characters, account, ads, or paid currency.

[Download Alderfield Farm](https://github.com/BabyCRTTV/alderfield-farm/releases/latest) · [Project site](https://babycrttv.github.io/alderfield-farm/) · [Edit game data](EDITING.md)

## Play on Windows

1. Download and extract **Alderfield-Farm-Windows-x64.zip**.
2. Run **Alderfield-Farm.exe** from the extracted folder.
3. Select **Harvest** and click the ripe starter rows. Visit **Barn** to sell stored goods. **Market** carries seeds, livestock, orchard trees, decorations, and land expansions.

The game autosaves locally. Plants and produce timers follow your device clock, including while the game is closed. Open **Settings → Files** to find your save and the editable game data.

## Play on Android

Download and install **Alderfield-Farm-Android.apk** on a 64-bit ARM Android phone or tablet. Rotate the device or open a foldable to change the view. The toolbar and menus fit portrait, landscape, and larger displays. Tap a tool and a tile, drag to pan, and pinch to zoom.

Both editions use the same farm and game data. Each device stores its own offline save. On Android, **Settings → Files** lets you copy and paste custom catalog and starter layout JSON.

## Controls

| Input | Farm controls |
| --- | --- |
| Mouse | Left-click to use a tool. Drag with the right or middle button to pan. Scroll to zoom. Hold left-click across plots to till, sow, water, or harvest. |
| Keyboard | **1–7** choose tools. **WASD** or arrows pan. **M** opens Market, **B** opens Barn, **C** centers the board, **+ / −** zoom, and **Esc** opens or closes Settings or cancels placement. |
| Touch | Tap a tool, then tap a tile. Drag the farm to pan and pinch to zoom. |
| Controller | Left stick pans, right stick aims, **A** uses the tool, **LB / RB** cycle tools, **LT / RT** zoom, **X** opens Market, **Y** opens Barn, and **Menu** opens Settings. While sowing, D-pad left/right selects seeds. Menus use D-pad, **A**, and **B**. |

**Settings** includes independent UI and text scaling, windowed and fullscreen modes, 30/60/120 FPS caps, VSync, an FPS counter, farm rendering scale, separate ambience and effects volume, and camera and controller sensitivity. The default cap is 60 FPS.

## Develop and export

Open `project.godot` in **Godot 4.7.2** and run the main scene. Install the matching Godot Windows export template through the editor, or pass the official `windows_release_x86_64.exe` template directly to the packaging script.

```sh
python3 tools/package_windows.py --godot godot
# Or point to a specific export template
python3 tools/package_windows.py --godot godot --template path/to/windows_release_x86_64.exe
```

The script writes the portable folder and a ZIP to `dist/`. Use the ZIP as the **Alderfield-Farm-Windows-x64.zip** release asset so the download link on the project site always follows the latest published release. Update `VERSION` and [CHANGELOG.md](CHANGELOG.md) to publish the next release. A version bump on `main` or a matching version tag starts the Windows build and launch check.

### Android export

Use the same Godot 4.7.2 editor with a Java installation and Android SDK Platform Tools and Build Tools 36.0.0.

```sh
python3 tools/fetch_godot_template.py /tmp/android_release.apk --template android_release.apk
python3 tools/package_android.py --template /tmp/android_release.apk
```

Set `ANDROID_HOME` and `JAVA_HOME`, plus Godot's `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER`, and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` variables. Keep the same Android signing key for app updates. Attach the APK and its SHA-256 file to the corresponding GitHub release.

Godot's license and attribution notices are included in [third-party/](third-party/).
