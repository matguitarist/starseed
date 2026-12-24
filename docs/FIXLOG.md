# Fix log

One entry per bug fixed: what broke, why, and the rule it teaches.

## 2026-12-23 An update that failed halfway could cost the mod
Installing archived the old copy first and then copied the new one in place, so a full disk or a bad file left neither. The new copy is now made completely next to its destination, then swapped in, and the old one comes back if the swap fails. `InstallSafetyTests` covers it.
Rule: make the new thing completely before touching the old one, and put the old one back when the swap fails.

## 2026-12-23 A link that opened the app said the Nexus key was missing
"Mod Manager Download" on nexusmods.com could launch Starseed, which handled the link before the Keychain had been read. Links now wait until the key was read.
Rule: whatever can launch the app (links, files, notifications) waits for what start-up loads.

## 2026-12-23 Reopening the window started everything again
With the menu bar icon on, closing and opening the window ran the start-up code again: a second update timer, a second game watcher, two reports after each game.
Rule: a window's `.task` runs each time the window appears; what belongs to the app runs once.

## 2026-12-23 The download queue moved on for the wrong mod
Any link that arrived took the first page off the queue, even a link for another mod or one that couldn't start. Each page now keeps its mod, file and profile, and only its own download takes it off.
Rule: match an answer to its question by identity, not by order of arrival.

## 2026-12-23 One profile's mods ended up in another
Switching profiles during a broken-mod search, or pressing ⌘Z after a switch, changed which mods were on, and the profile in use recorded it. Both are closed: no switch during the search, and a switch forgets the undo steps.
Rule: when changes are recorded into "the current one", changing which one is current must first end everything that still acts on the old one.

## 2026-12-23 Pages showed an old search, picture or save
A slow answer landed after the search or the row had changed. Each load now compares what it was asked for with what is shown before it writes.
Rule: after every `await`, check that the question is still the current one.

## 2026-12-23 The raw editor dropped the comments in config.json
It showed the file parsed and written again, not the file. It now edits the text as it is, and opens files that don't parse so they can be repaired.
Rule: an editor called "raw" shows the bytes on disk.
