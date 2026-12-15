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
                "The Not equippable armor or weapon quick rule now greeds on shields your character cannot equip.",
                "This window. Open it again with /autoroll changelog.",
            },
        },
    },
})
