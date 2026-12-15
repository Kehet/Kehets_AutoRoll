local _, ns = ...
local AutoRoll = ns.AutoRoll

-- Shown once after login when the player updates. Newest version first; write each change for players, not as a commit subject.
LibStub("LibKehetsChangelog-1.0"):Register("Kehets_AutoRoll", {
    title = "Kehet's AutoRoll",
    icon = "Interface\\Icons\\INV_Misc_Dice_02",
    getSaved = function() return AutoRoll.db end,
    entries = {
        {
            version = "1.8.0",
            changes = {
                "The Profiles page can switch the profile when you join a party or raid, and back when you leave. Pick a profile for World, Party and Raid under Switch profile by group.",
                "Each switch prints a message. Turn it off with Profile switches on the Messages page.",
                "The Not equippable armor or weapon quick rule now also greeds on shields your character cannot equip.",
                {
                    text = "Weapons your class can learn from a weapon master now count as equippable, so the Not equippable weapon rule no longer greeds on them before you train the skill.",
                    flavors = { "classic", "forever" },
                },
                "|cFFFFD100Your rules do not change by themselves.|r If you want this for shields, open /autoroll, go to Rules and click Not equippable armor or weapon again. It adds only the missing shield rule. Do this in each profile that uses it.",
                "This window. Open it again with /autoroll changelog.",
            },
        },
    },
})
