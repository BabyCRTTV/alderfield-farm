# Editing Alderfield Farm

On Windows, open **Settings → Files → Open data folder**. The Windows download includes two JSON files in `game-data/` beside the executable. Use a text editor, save as UTF-8 JSON, and restart the game.

| File | What you can edit |
| --- | --- |
| `catalog.json` | Farm name, starting coins, seed and animal prices, growth or harvest times in seconds, crop sale values, unlock levels, and milestone rewards |
| `starter.json` | Starting seeds, tilled rectangles, crop age, paths, fence runs, the pond, and the positions of trees, buildings, and livestock |
| `art/<name>.png` | Optional transparent sprite replacements. Use an existing art name, such as `cow.png`, `apple.png`, or `crop_turnip.png`. |

Catalog entries use stable lowercase IDs. Existing saves refer to these IDs. Keep an ID when changing its label, price, timing, or art. Changing a price changes future transactions. An already-growing crop retains its scheduled harvest time until the next planting.

`starter.json` primarily sets up new farms. Coordinates are zero-based **[column, row]**. Plot rectangles use **[column, row, width, height]**. An `age` of 0 is freshly planted and an age of 1 is ready for harvest. Farm-edge scenery, paths, fences, and the pond are loaded from the layout each run.

To preview a new layout, back up your save first. With the game closed, move both `farm-save.json` and `farm-save.json.bak` out of the save folder. The next launch starts a fresh farm. Restore those backups with the game closed when you want to return to your old farm. Use **Settings → Files → Open save folder** to locate the files.

The game uses its included defaults if an edited file can't be read or fails validation. Check **Settings → Files** for the message. For code, rendering, and interface edits, the complete Godot project is in the repository.

On Android, open **Settings → Files**, tap **Copy JSON** next to the file you want to change, and paste it into a text editor. Copy the edited JSON, tap **Paste JSON** in the game, then reopen the app. The game validates the contents before saving. Each device keeps its own farm save.
