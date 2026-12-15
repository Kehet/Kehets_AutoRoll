local _, ns = ...
local AutoRoll = ns.AutoRoll

-- Shown once after login when the player updates. Newest version first.
--
-- Every change a player would notice gets a line here, in the same PR: new features, changed behaviour,
-- fixes they could have run into, and anything they have to do themselves. Skip internal changes.
-- Add the line to the entry of the next release (a new entry if there is none yet): a minor bump
-- for feat, a patch bump for fix, as release-please counts them.
-- Tone: short, to the point and friendly. One change per line, written for players, not as a commit subject.
LibStub("LibKehetsChangelog-1.0"):Register("Kehets_AutoRoll", {
    title = "Kehet's AutoRoll",
    icon = "Interface\\Icons\\INV_Misc_Dice_02",
    getSaved = function() return AutoRoll.db end,
    entries = {
        {
            version = "1.8.0",
            changes = {
                "Profiles can now switch by themselves when you join a party or raid. Set them up under Switch profile by group on the Profiles page.",
                "Each switch says so in chat. Don't need it? Turn off Profile switches on the Messages page.",
                "Not equippable armor or weapon now also greeds on shields you can't use.",
                "|cFFFFD100Your existing rules stay as they are.|r Want the shield rule? Open /autoroll, go to Rules and click Not equippable armor or weapon again. It adds only the shield rule. Repeat for each profile.",
                "Hello! This window shows what's new after each update. Open it any time with /autoroll changelog.",
            },
        },
    },
})
