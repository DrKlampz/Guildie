-- Tells you when a newer version of this addon exists. WoW addons cannot look anything up online, so this works the way
-- most addons do: players running this addon quietly tell each other (guild, group, and a reply to the person who has an
-- older copy) which version they have, and whoever sees a higher number than their own says so once in chat.
local ADDON = ...
local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
if not (GetMeta and C_ChatInfo and C_ChatInfo.SendAddonMessage and C_ChatInfo.RegisterAddonMessagePrefix) then return end

local function Parse(v)
    if type(v) ~= "string" then return nil end
    local a, b, c = v:match("(%d+)%.(%d+)%.?(%d*)")
    if not a then return nil end
    return { tonumber(a), tonumber(b), tonumber(c) or 0 }
end
local function Newer(x, y)   -- is x higher than y
    for i = 1, 3 do
        if x[i] ~= y[i] then return x[i] > y[i] end
    end
    return false
end

local verText = GetMeta(ADDON, "Version")
local mine = Parse(verText)
if not mine then return end   -- a development copy with no real version number
local shown = ("v%d.%d.%d"):format(mine[1], mine[2], mine[3])
local title = GetMeta(ADDON, "Title") or ADDON
title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")

local PREFIX = (ADDON .. "_ver"):sub(1, 16)
pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)

local told, replied, lastSend = {}, {}, 0
local function MyFullName()
    local a, b = UnitName("player")
    if type(a) == "string" and type(b) == "string" and b ~= "" and not a:find(" ", 1, true) then
        local r1 = GetRealmName and GetRealmName()
        local r2 = GetNormalizedRealmName and GetNormalizedRealmName()
        if b ~= r1 and b ~= r2 and not b:find("^CAMWOW") then return a .. " " .. b end
    end
    return a
end
local me, meFirst = MyFullName(), UnitName("player")

local function Send(channel, target)
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V1:" .. shown, channel, target)
end

local function Broadcast()
    local now = GetTime()
    if now - lastSend < 20 then return end
    lastSend = now
    if IsInGuild and IsInGuild() then Send("GUILD") end
    if IsInRaid and IsInRaid() then Send("RAID")
    elseif IsInGroup and IsInGroup() then Send("PARTY") end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("CHAT_MSG_ADDON")
f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "PLAYER_LOGIN" then
        if C_Timer and C_Timer.After then C_Timer.After(12, Broadcast) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        if C_Timer and C_Timer.After then C_Timer.After(4, Broadcast) end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = a1, a2, a3, a4
        if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
        local short = sender:gsub("%-.*$", "")
        if short == me or short == meFirst then return end
        local theirs = Parse(text:match("^V1:(.+)$"))
        if not theirs then return end
        if Newer(theirs, mine) then
            local key = theirs[1] .. "." .. theirs[2] .. "." .. theirs[3]
            if not told[key] then
                told[key] = true
                print(("|cffffd100%s|r: a newer version (v%s) is out. You have %s. Update it from CurseForge, Wago or GitHub."):format(title, key, shown))
            end
        elseif Newer(mine, theirs) and not replied[short] and channel ~= "WHISPER" then
            replied[short] = true   -- let them know once, so they hear about the update too
            Send("WHISPER", sender)
        end
    end
end)
