#!/usr/bin/env python3
"""Makes a sample home folder for Starseed's test runs: the game, mods, profiles, a save and a log.

Usage: tools/make_test_home.py /tmp/<name>-home   (removed and made again)
"""

import json
import shutil
import sys
from pathlib import Path

GAME = "Library/Application Support/Steam/steamapps/common/Stardew Valley/Contents/MacOS"
SUPPORT = "Library/Application Support/StardewModManager"


def manifest(name, unique_id, version, author="Sample", nexus=None, pack_for=None, needs=()):
    data = {"Name": name, "Author": author, "Version": version, "Description": f"{name} for Stardew Valley.",
            "UniqueID": unique_id, "MinimumApiVersion": "4.0.0"}
    if nexus:
        data["UpdateKeys"] = [f"Nexus:{nexus}"]
    if pack_for:
        data["ContentPackFor"] = pack_for
    if needs:
        data["Dependencies"] = list(needs)
    return data


MODS = {
    "ConsoleCommands": manifest("Console Commands", "SMAPI.ConsoleCommands", "4.1.10", "SMAPI"),
    "SaveBackup": manifest("Save Backup", "SMAPI.SaveBackup", "4.1.10", "SMAPI"),
    "ContentPatcher": manifest("Content Patcher", "Pathoschild.ContentPatcher", "2.0.0", "Pathoschild", 1915),
    "LookupAnything": manifest("Lookup Anything", "Pathoschild.LookupAnything", "1.50.0", "Pathoschild", 541),
    "Automate": manifest("Automate", "Pathoschild.Automate", "2.3.0", "Pathoschild", 1063),
    "GenericModConfigMenu": manifest("Generic Mod Config Menu", "spacechase0.GenericModConfigMenu", "1.14.1", "spacechase0", 5098),
    # Needs a newer Content Patcher than the one above.
    "[CP] Cozy Farmhouse": manifest("Cozy Farmhouse", "Sample.CozyFarmhouse", "1.2.0",
                                    pack_for={"UniqueID": "Pathoschild.ContentPatcher", "MinimumVersion": "2.5.0"}),
    # Needs a mod that isn't there.
    "Orchard": manifest("Orchard", "Sample.Orchard", "0.9.0", needs=[{"UniqueID": "spacechase0.SpaceCore", "IsRequired": True}]),
    ".Night Market Lights": manifest("Night Market Lights", "Sample.NightMarketLights", "1.0.0"),
}

CONFIGS = {
    "LookupAnything": '{\n  // Hide the menu when the key is released.\n  "HideOnKeyUp": false,\n  "ScrollAmount": 160,\n'
                      '  "Controls": {\n    "ToggleLookup": "F1",\n    "ToggleSearch": "LeftShift + F1"\n  }\n}\n',
    # A comma is missing: opens as text, to be repaired.
    "GenericModConfigMenu": '{\n  "ScrollSpeed": 120\n  "OpenMenuKey": "None"\n}\n',
}

SAVE = """<?xml version="1.0" encoding="utf-8"?><Farmer><name>Robin</name><farmName>Willow</farmName>
<gameVersion>1.6.15</gameVersion><dayOfMonthForSaveGame>12</dayOfMonthForSaveGame>
<seasonForSaveGame>1</seasonForSaveGame><yearForSaveGame>2</yearForSaveGame></Farmer>
"""

LOG = """[09:00:00 INFO  SMAPI] SMAPI 4.1.10 with Stardew Valley 1.6.15 build 24356 on macOS Unix 15.0.0
[09:00:00 INFO  SMAPI] Mods go here: /tmp/Mods
[09:00:02 INFO  SMAPI] Loaded 3 mods:
[09:00:02 INFO  SMAPI]    Automate 2.3.0 by Pathoschild | Automate for Stardew Valley.
[09:00:02 INFO  SMAPI]    Content Patcher 2.0.0 by Pathoschild | Content Patcher for Stardew Valley.
[09:00:02 INFO  SMAPI]    Lookup Anything 1.50.0 by Pathoschild | Lookup Anything for Stardew Valley.
[09:00:02 ERROR SMAPI] Skipped mods
[09:00:02 ERROR SMAPI]    - Orchard 0.9.0 because it needs mods which aren't installed (spacechase0.SpaceCore).
[09:00:05 WARN  Content Patcher] Ignored Cozy Farmhouse: it needs a newer Content Patcher.
"""


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def main():
    if len(sys.argv) != 2 or not sys.argv[1].startswith(("/tmp/", "/private/tmp/")) or ".." in sys.argv[1]:
        sys.exit(__doc__)
    home = Path(sys.argv[1])
    shutil.rmtree(home, ignore_errors=True)
    game = home / GAME
    write(game / "Stardew Valley.dll", "")
    write(game / "StardewModdingAPI.dll", "")
    write(game / "Stardew Valley.deps.json", '{ "libraries": { "Stardew Valley/1.6.15.24356": {} } }')
    for folder, data in MODS.items():
        write(game / "Mods" / folder / "manifest.json", json.dumps(data, indent=2))
    for folder, text in CONFIGS.items():
        write(game / "Mods" / folder / "config.json", text)

    write(home / SUPPORT / "config.json", json.dumps({"mods_path": str(game / "Mods")}))
    enabled = [data["UniqueID"] for folder, data in MODS.items() if not folder.startswith(".")]
    coop = ["SMAPI.ConsoleCommands", "SMAPI.SaveBackup", "Pathoschild.ContentPatcher", "Pathoschild.Automate",
            "Sample.NightMarketLights", "spacechase0.SpaceCore"]
    write(home / SUPPORT / "profiles.json", json.dumps({"Default": enabled, "Co-op farm": coop}, indent=2))

    save = home / ".config/StardewValley/Saves/Willow_123456789"
    write(save / "SaveGameInfo", SAVE)
    write(save / "Willow_123456789", '<SaveGame><modData><item><key><string>spacechase0.SpaceCore/Skill</string></key></item></modData></SaveGame>')
    write(home / ".config/StardewValley/ErrorLogs/SMAPI-latest.txt", LOG)


if __name__ == "__main__":
    main()
