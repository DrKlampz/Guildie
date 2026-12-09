-- Generated from CHANGELOG.md by make_changelog_lua.py. Read by the shared What's new window.
local C = _G.AddonChangelog or {}
_G.AddonChangelog = C
C["Guildie"] = {
    { v = "1.15.18", "Fixed: typing a color code in the color picker's box and pressing Apply gave an error on this client; it now sets the color", "New: 24 more corner pieces to choose from under Options and looks > Artwork > Corner pieces: Chinese fret, cloud and wave, Celtic knots, scrollwork, flourishes and geometric styles" },
    { v = "1.15.17", "New: the issue window (/issues) has a \"Copy for Discord\" button: it puts the issues in a message ready to paste into a Discord DM (add-ons cannot reach Discord themselves). Routine records such as a throttled auction house or a sound that played are filed under Notes, not counted as issues" },
    { v = "1.15.16", "Changed: with \"Group alts\" on, the online character stands for the group. When a main is offline but one of their characters is online, that character's row shows the +N and the group's gold, and the main's row is hidden. Turn \"Group alts\" off to see every character. If the main is online too, an online alt sits right under them", "New: the Loot tab keeps a log of everything that drops while two or more guildmates are in an instance together, saved between sessions. Two buttons above the list switch between Raids and Dungeons, each run (instance and day) has a heading, and hovering an item shows where it dropped and who got it. There is a \"Hide grey items\" box and a \"Clear log\" button" },
    { v = "1.15.15", "Changed: the Look options window is roomier, so the controls no longer crowd each other" },
    { v = "1.15.14", "New: crests for the window watermark. Pick one from the watermark/emblem list in the Look options: the Horde and Alliance crests, the Alliance lion, Kirin Tor, a Horde symbol, and a crest for every race (Human, Dwarf, Night Elf, Gnome, Draenei, Worgen, Orc, Troll, Tauren, Forsaken, Blood Elf, Goblin, Pandaren). The race and faction crests always show in their own colors" },
    { v = "1.15.13", "Fixed: with \"Group alts\" on, an alt who was online was hidden behind their offline main. Anyone online now keeps their own row" },
    { v = "1.15.12", "Windows, including the Armory, can now be closed in combat" },
    { v = "1.15.11", "Release packaging fixed so the zip is built and published again" },
    { v = "1.15.10", "Redrawn anarchy symbol with a hand-brushed, worn look" },
    { v = "1.15.9", "New background symbols: sword, crossed swords, shield, sun and paw print", "The background symbol can now be rotated and mirrored" },
    { v = "1.15.8", "New background symbols: Celtic cross, anarchy, peace sign, skull and crossbones, radiation, atom, infinity, lightning bolt, anchor, Helm of Awe, valknut, Eye of Providence, triskele and fleur-de-lis", "The background symbol can now be moved left, right, up and down, and resized", "Picking a color for a piece of artwork now turns its own-color option on, so the color changes at once" },
    { v = "1.15.7", "Every piece of artwork (corners, crest, edge pattern, title banner, divider, middle emblem) can now have its own color. New \"Your file\" emblem slots show your own faction, race and city images from the Media folder." },
}
