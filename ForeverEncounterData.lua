local _, namespace = ...

local fixates = {"enemy 426662", "enemy 426663"}
for _, npc in ipairs({
    "129802", "133482", "231014", "235631", "illusionary vulpin",
    "spawn of g'huun", "smuggled crawg", "sergeant bainbridge", "blacktooth scrapper",
    "irontide grenadier", "feral bloodswarmer", "earthrager", "crawler mine", "rezan",
}) do
    fixates[#fixates + 1] = "player 321891 | " .. npc
    fixates[#fixates + 1] = "player jagged maw | " .. npc
end

-- Whiiskeyz Wago export, checked against the Forever 1.60.1 spell catalog.
namespace.ForeverEncounterDefaults = {
    casts = "3636 important",
    pandemic = table.concat({
        "703", "1943", "2818", "63106", "207690", "212463", "258179",
        "278946", "283668", "284401", "284402", "285135", "292711",
        "295425", "316220", "334342", "342938",
    }, "\n"),
    fixates = table.concat(fixates, "\n"),
    npcs = "",
    appearance = table.concat({
        "boss FFD24DFF", "important FFA233FF", "glow 82FF60FF",
        "automatic on", "dots 5", "speed 1", "thickness 2",
        "pandemic on", "refresh 30", "auraedge FFE000FF", "auratimer FFE000FF",
        "fixate on", "fixatecolor 19C040FF", "fixatetext On You", "fixatex 0", "fixatey 20",
    }, "\n"),
}
