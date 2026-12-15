local ADDON_NAME, ns = ...

local AutoRoll = { name = "Kehet's AutoRoll", chatPrefix = "|cFF009900AutoRoll|r: " }
ns.AutoRoll = AutoRoll
LibStub("LibKehetsVerbosity-2.0"):Embed(AutoRoll, function() return AutoRoll.profile end)

-- Messages the player can turn off or move on the Messages tab. Answers to slash commands always print.
AutoRoll:RegisterMessageTypes({
    banner = {
        name = "Login message",
        desc = "The line that says the addon is enabled.",
        order = 1,
    },
    roll = {
        name = "Rolls",
        desc = "Each automatic roll and the rule that made it. Dry run always shows them.",
        order = 2,
    },
    profile = {
        name = "Profile switches",
        desc = "When joining or leaving a party or raid switches the profile.",
        order = 3,
    },
    debug = {
        name = "Debug output",
        desc = "When no rule matches an item, the item details and why each rule did not match.",
        order = 4,
        shown = false,
        tag = "|cFF66B2FF[Debug]|r",
    },
})

-- Rules are not part of the defaults: the defaults are filled in on every load, which would bring
-- back rules the user deleted. EnsureRules gives a new profile an empty list instead.
local DEFAULTS = {
    enabled = true,
    autoConfirm = true,
    autoConfirmDisenchant = true,
    dryRun = false,
}

local DEFAULT_PROFILE = "Default"

-- Group types that can each have a profile, in the order the Profiles page shows them
AutoRoll.GROUP_TYPES = {
    { key = "world", label = "World" },
    { key = "party", label = "Party" },
    { key = "raid", label = "Raid" },
}

-- Rolls this addon made, so only their bind-on-pickup and disenchant confirmations are accepted automatically
local pendingRolls = {}

-- Fills in what the profile lacks, without touching what the player has
local function CopyDefaults(profile)
    for key, value in pairs(DEFAULTS) do
        if profile[key] == nil then
            profile[key] = value
        end
    end
end

-- The key AceDB-3.0 saved this character under. Since AceDB minor 40, clients with regional unique names,
-- such as WoW: Forever, key characters as "Name Surname" instead of "Name - Realm". Older copies of AceDB
-- may have been loaded instead, so a key of either form that is already saved is used.
local function GetCharacterKey(profileKeys)
    local name, surname = UnitNameUnmodified("player")
    local realmKey = name .. " - " .. GetRealmName()
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        local regionalKey = surname and (name .. " " .. tostring(surname)) or name
        if profileKeys[regionalKey] or not profileKeys[realmKey] then
            return regionalKey
        end
    end
    return realmKey
end

-- KehetsAutoRollDB keeps the layout of AceDB-3.0, which versions up to 1.6 saved through:
-- { profileKeys = { ["Name - Realm"] = profileName }, profiles = { [profileName] = profile } }.
-- Saved rules and settings load as they are, and an older version can still read them.
function AutoRoll:LoadSavedVariables()
    if type(KehetsAutoRollDB) ~= "table" then
        KehetsAutoRollDB = {}
    end
    local db = KehetsAutoRollDB
    -- Saved data without a changelog version is from 1.7.0 or older: show what changed since then.
    -- A new install has no saved data, and the changelog library records it as up to date.
    if db.changelogSeen == nil and next(db) ~= nil then
        db.changelogSeen = "1.7.0"
    end
    if type(db.profileKeys) ~= "table" then
        db.profileKeys = {}
    end
    if type(db.profiles) ~= "table" then
        db.profiles = {}
    end
    self.db = db
    self.characterKey = GetCharacterKey(db.profileKeys)
    self:SetProfile(db.profileKeys[self.characterKey] or DEFAULT_PROFILE)
end

function AutoRoll:SetProfile(name)
    local profiles = self.db.profiles
    if type(profiles[name]) ~= "table" then
        profiles[name] = {}
    end
    self.db.profileKeys[self.characterKey] = name
    self.profileName = name
    self.profile = profiles[name]
    self:OnProfileUpdated()
end

function AutoRoll:GetProfileNames()
    local names = { [DEFAULT_PROFILE] = true, [self.characterKey] = true }
    for name in pairs(self.db.profiles) do
        names[name] = true
    end
    local sorted = {}
    for name in pairs(names) do
        table.insert(sorted, name)
    end
    table.sort(sorted)
    return sorted
end

function AutoRoll:CopyProfile(source)
    local from = self.db.profiles[source]
    if type(from) ~= "table" or source == self.profileName then
        return
    end
    wipe(self.profile)
    for key, value in pairs(CopyTable(from)) do
        self.profile[key] = value
    end
    self:OnProfileUpdated()
end

function AutoRoll:ResetProfile()
    wipe(self.profile)
    self:OnProfileUpdated()
end

-- The profile in use cannot be deleted. Characters that used a deleted profile go back to Default,
-- and group types that switched to it no longer switch.
function AutoRoll:DeleteProfile(name)
    if name == self.profileName then
        return
    end
    self.db.profiles[name] = nil
    for character, profileName in pairs(self.db.profileKeys) do
        if profileName == name then
            self.db.profileKeys[character] = nil
        end
    end
    for character, groupProfiles in pairs(self.db.groupProfiles or {}) do
        for groupType, profileName in pairs(groupProfiles) do
            if profileName == name then
                groupProfiles[groupType] = nil
            end
        end
        if next(groupProfiles) == nil then
            self.db.groupProfiles[character] = nil
        end
    end
end

-- The profile this character switches to for each group type, saved per character next to profileKeys:
-- { groupProfiles = { [characterKey] = { world = profileName, party = profileName, raid = profileName } } }
function AutoRoll:GetGroupProfile(groupType)
    local groupProfiles = self.db.groupProfiles and self.db.groupProfiles[self.characterKey]
    return groupProfiles and groupProfiles[groupType]
end

-- nil turns switching off for the group type. A profile set for the current group type is used at once.
function AutoRoll:SetGroupProfile(groupType, name)
    local db = self.db
    if type(db.groupProfiles) ~= "table" then
        db.groupProfiles = {}
    end
    local groupProfiles = db.groupProfiles[self.characterKey] or {}
    groupProfiles[groupType] = name
    db.groupProfiles[self.characterKey] = next(groupProfiles) and groupProfiles or nil
    self:UpdateGroupProfile(true)
end

local function GetGroupType()
    if IsInRaid() then
        return "raid"
    elseif IsInGroup() then
        return "party"
    end
    return "world"
end

-- Switches only when the group type changes, so a profile picked by hand stays until the next change
function AutoRoll:UpdateGroupProfile(force)
    local groupType = GetGroupType()
    if groupType == self.groupType and not force then
        return
    end
    self.groupType = groupType
    local name = self:GetGroupProfile(groupType)
    if name and name ~= self.profileName then
        self:SetProfile(name)
        self:Notify("profile", "Switched to the profile \"" .. name .. "\" (" .. groupType .. ")")
    end
end

function AutoRoll:GROUP_ROSTER_UPDATE()
    self:UpdateGroupProfile()
end

function AutoRoll:PLAYER_ENTERING_WORLD()
    self:UpdateGroupProfile()
end

function AutoRoll:OnProfileUpdated()
    CopyDefaults(self.profile)
    self:EnsureRules()
    self:MigrateMessageSettings()
    self:RefreshOptions()
end

function AutoRoll:EnsureRules()
    if not self.profile.rules then
        self.profile.rules = {}
    end
    ns.MigrateRules(self.profile.rules)
end

-- Print rolls to chat and Debug output were settings of their own before the Messages tab
function AutoRoll:MigrateMessageSettings()
    local profile = self.profile
    if profile.announce ~= nil then
        self:SetMessageShown("roll", profile.announce)
        profile.announce = nil
    end
    if profile.debug ~= nil then
        self:SetMessageShown("debug", profile.debug)
        profile.debug = nil
    end
end

function AutoRoll:START_LOOT_ROLL(event, rollID)
    if not self.profile.enabled then
        return
    end

    local link = GetLootRollItemLink(rollID)
    if not link then
        return
    end

    local _, name, _, quality, bindOnPickup, canNeed, canGreed, canDisenchant = GetLootRollItemInfo(rollID)
    local roll = {
        name = name,
        quality = quality,
        bindOnPickup = bindOnPickup and true or false,
        canNeed = canNeed and true or false,
        canGreed = canGreed and true or false,
        canDisenchant = canDisenchant and true or false,
    }

    ns.WhenItemLoaded(link, function()
        self:HandleRoll(rollID, ns.DescribeItem(link, roll))
    end)
end

function AutoRoll:HandleRoll(rollID, item)
    local rule, index = ns.Evaluate(self.profile.rules, item)
    if not rule then
        self:Announce("No rule matched " .. item.link .. ", roll manually")
        if self:IsMessageShown("debug") then
            self:ExplainRules(item)
        end
        return
    end

    local action = ns.ACTIONS[rule.action]
    self:Announce(string.format("%s%s|r %s (rule %d: %s)", action.color, action.label, item.link, index, rule.name))

    if action.rollType and not self.profile.dryRun then
        pendingRolls[rollID] = true
        RollOnLoot(rollID, action.rollType)
    end
end

-- Why each rule did not match, printed as debug output after "No rule matched"
function AutoRoll:ExplainRules(item)
    local rolls, details = ns.DescribeFacts(item)
    self:Debug(item.link .. ": " .. rolls)
    self:Debug("  " .. details)
    for index, rule in ipairs(self.profile.rules) do
        self:Debug(string.format("  %d. %s: %s", index, rule.name, ns.ExplainRule(rule, item) or "matches"))
    end
end

-- Rolls that need confirmation, such as on bind-on-pickup items, ask here. Mists of Pandaria Classic
-- has no separate disenchant event, so a Disenchant roll is told apart by its roll type.
function AutoRoll:CONFIRM_LOOT_ROLL(event, rollID, rollType)
    if not pendingRolls[rollID] then
        return
    end

    local confirm = self.profile.autoConfirm
    if rollType == ns.ACTIONS.disenchant.rollType then
        confirm = self.profile.autoConfirmDisenchant
    end
    if not confirm then
        return
    end

    ConfirmLootRoll(rollID, rollType)
    StaticPopup_Hide("CONFIRM_LOOT_ROLL", rollID)
end

function AutoRoll:CANCEL_LOOT_ROLL(event, rollID)
    pendingRolls[rollID] = nil
end

-- Dry run always shows the roll, since the message is the only place it shows what it would have done
function AutoRoll:Announce(message)
    if self.profile.dryRun then
        self:Notify("roll", "|cFF9D9D9D[Dry run]|r " .. message, { force = true })
    else
        self:Notify("roll", message)
    end
end

function AutoRoll:Debug(message)
    self:Notify("debug", message)
end

-- Show which rule would handle an item, assuming every roll type is available
function AutoRoll:TestItem(link)
    if not link or not link:find("|Hitem:") then
        self:Print("Usage: /autoroll test <shift-click an item>")
        return
    end

    ns.WhenItemLoaded(link, function()
        local item = ns.DescribeItem(link, { canNeed = true, canGreed = true, canDisenchant = true })
        local rule, index = ns.Evaluate(self.profile.rules, item)

        local rolls, details = ns.DescribeFacts(item)
        self:Print(link .. ": " .. rolls)
        self:Print("  " .. details)
        if rule then
            local action = ns.ACTIONS[rule.action]
            self:Print(string.format("Would %s%s|r (rule %d: %s)", action.color, action.label, index, rule.name))
        else
            self:Print("No rule matches, you would roll manually")
            for ruleIndex, testRule in ipairs(self.profile.rules) do
                self:Print(string.format("  %d. %s: %s", ruleIndex, testRule.name, ns.ExplainRule(testRule, item)))
            end
        end
        self:Print("The test assumes Need, Greed and Disenchant are all available.")
    end)
end

function AutoRoll:PrintRules()
    local rules = self.profile.rules
    if #rules == 0 then
        self:Print("No rules. Add them, or use the quick rules, on the Rules page of /autoroll.")
        return
    end
    for index, rule in ipairs(rules) do
        local state = rule.enabled and "" or " |cFF9D9D9D(disabled)|r"
        self:Print(string.format("%d. %s%s: %s", index, rule.name, state, ns.DescribeRule(rule)))
    end
end

function AutoRoll:HandleSlashCommand(input)
    local command, rest = input:match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()

    if command == "" or command == "config" then
        self:OpenOptions()
    elseif command == "on" or command == "off" then
        self.profile.enabled = command == "on"
        self:RefreshOptions()
        self:Print(self.profile.enabled and "Automatic rolling on." or "Automatic rolling off.")
    elseif command == "dry" then
        self.profile.dryRun = not self.profile.dryRun
        self:RefreshOptions()
        self:Print(self.profile.dryRun and "Dry run on: rolls are printed but not made." or "Dry run off.")
    elseif command == "rules" then
        self:PrintRules()
    elseif command == "test" then
        self:TestItem(rest)
    elseif command == "changelog" then
        LibStub("LibKehetsChangelog-1.0"):Show("Kehets_AutoRoll")
    else
        self:Print("Unknown command.")
        self:Print(" '/autoroll' to open the settings")
        self:Print(" '/autoroll on' or '/autoroll off' to turn automatic rolling on or off")
        self:Print(" '/autoroll dry' to turn dry run on or off")
        self:Print(" '/autoroll rules' to list the rules in chat")
        self:Print(" '/autoroll test <item link>' to see which rule an item would match")
        self:Print(" '/autoroll changelog' to see what changed in each version")
    end
end

SLASH_KEHETSAUTOROLL1 = "/autoroll"
SLASH_KEHETSAUTOROLL2 = "/kar"
SlashCmdList.KEHETSAUTOROLL = function(input)
    AutoRoll:HandleSlashCommand(input)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON_NAME then
            self:UnregisterEvent("ADDON_LOADED")
            AutoRoll:LoadSavedVariables()
            AutoRoll:SetupOptions()
        end
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        AutoRoll:Notify("banner", "Enabled - Use /autoroll or /kar to open the settings, /autoroll on or /autoroll off to turn automatic rolling on or off")
        self:RegisterEvent("START_LOOT_ROLL")
        self:RegisterEvent("CONFIRM_LOOT_ROLL")
        self:RegisterEvent("CANCEL_LOOT_ROLL")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        AutoRoll[event](AutoRoll, event, ...)
    end
end)
