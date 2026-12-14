-- Guildie Armory window: guild roster on the left, gear + talents on the right
local ADDON_NAME, ns = ...
local A = ns.Armory

local W, H = 1010, 610
local LIST_W = 480
local ROWS, ROW_H = 22, 18
local frame, rows, slotButtons, talentButtons = nil, {}, {}, {}
local ShowTab                 -- assigned in Build: switch the window to another tab
local currentTab = "roster"
local entries, offset, selected, sortBy, sortAsc = {}, 0, nil, "ilvl", false
local expanded, stash = {}, {}   -- expanded[mainKey]: show the rest of that group under its head row; stash[mainKey]: the rows folded away

local SLOT_LABEL = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [15] = "Back", [5] = "Chest", [9] = "Wrist",
    [10] = "Hands", [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Ring", [12] = "Ring",
    [13] = "Trinket", [14] = "Trinket", [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged",
}

local IsSecret = function(v) return issecretvalue ~= nil and issecretvalue(v) end

local function ClassHex(file)
    if not file then return "ffaaaaaa" end
    if C_ClassColor and C_ClassColor.GetClassColor then
        local ok, c = pcall(C_ClassColor.GetClassColor, file)
        if ok and c and c.GenerateHexColor then return c:GenerateHexColor() end
    end
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
    return c and c.colorStr or "ffaaaaaa"
end

local function Age(t)
    if not t then return "" end
    local now = (GetServerTime and GetServerTime()) or time()
    local d = math.max(0, now - t)
    if d < 90 then return "now" end
    if d < 3600 then return math.floor(d / 60) .. "m" end
    if d < 86400 then return math.floor(d / 3600) .. "h" end
    return math.floor(d / 86400) .. "d"
end

local function ItemInfo(str)
    local id = tonumber(str:match("^(%d+)"))
    local name, link, quality
    if C_Item and C_Item.GetItemInfo then
        local ok, n, l, q = pcall(C_Item.GetItemInfo, "item:" .. str)
        if ok then name, link, quality = n, l, q end
    end
    if not name and id and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    return id, name, link, quality, icon
end

local function QualityColor(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function Hidden(rec, flag) return rec and rec.hidden and rec.hidden:find(flag, 1, true) ~= nil end

local function GoldText(copper)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        local ok, s = pcall(C_CurrencyInfo.GetCoinTextureString, copper)
        if ok and s then return s end
    end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function Commas(n)
    local s = tostring(math.floor(n))
    while true do
        local r, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        s = r
        if k == 0 then return s end
    end
end

local function GoldShort(copper)
    if copper >= 10000 then return "|cffffd700" .. Commas(copper / 10000) .. "g|r" end
    if copper >= 100 then return "|cffc7c7cf" .. math.floor(copper / 100) .. "s|r" end
    return "|cffeda55f" .. copper .. "c|r"
end

local function ClassName(file)
    if not file then return "" end
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or file:sub(1, 1) .. file:sub(2):lower()
end

local function SeenText(e)
    if e.gone then return "|cff666666left|r" end
    if e.online then return "|cff55ff55Online|r" end
    if e.groupOnline then return "|cff55ff55Online|r" end      -- one of this person's other characters is online
    local h = e.lastOnline
    if not h then return "|cff555555-|r" end
    if h < 1 then return "|cff888888<1h|r" end
    if h < 24 then return "|cff888888" .. math.floor(h) .. "h|r" end
    if h < 24 * 30 then return "|cff888888" .. math.floor(h / 24) .. "d|r" end
    return "|cff666666" .. math.floor(h / (24 * 30)) .. "mo|r"
end

local function ShownGold(rec)
    return rec and rec.gold and (rec.source == "self" or not Hidden(rec, "M")) and rec.gold or nil
end

-- Combined gold of one player's linked characters. Only characters whose gold is shared (or
-- yours) count; "shared" is how many of the "size" characters that was.
local function GroupGold(key, data)
    local group = ns.Alts and ns.Alts.GroupOf(key) or { key }
    local total, shared = 0, 0
    for _, k in ipairs(group) do
        local g = ShownGold(data[k])
        if g then total = total + g shared = shared + 1 end
    end
    return total, shared, #group
end

local InsertLink = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink

---------------------------------------------------------------------------
-- Data for the list: every roster member, merged with armory records
---------------------------------------------------------------------------
-- One list entry for a member key, even when the roster list is hiding them (grouped alts).
local function EntryFor(key)
    local data = A.GuildTable() or {}
    for _, r in ipairs(ns.RosterEntries()) do
        if r.key == key then
            local rec = data[key]
            return { key = key, name = r.name, class = (rec and rec.class) or r.class,
                     level = r.level or (rec and rec.level), online = r.online, rec = rec }
        end
    end
    local rec = data[key]
    if rec then return { key = key, name = rec.name or key, class = rec.class, level = rec.level, rec = rec, gone = true } end
end

local function BuildEntries()
    wipe(entries)
    local data = A.GuildTable() or {}
    local seen = {}
    if IsInGuild() then
        for i = 1, (GetNumGuildMembers() or 0) do
            local name, _, _, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
            if name and not IsSecret(name) then
                local k = A.Key(name)
                seen[k] = true
                local rec = data[k]
                local lastOnline
                if not online and GetGuildRosterLastOnline then
                    local ok, y, mo, d, h = pcall(GetGuildRosterLastOnline, i)
                    if ok and (y or mo or d or h) then
                        lastOnline = (((y or 0) * 12 + (mo or 0)) * 30 + (d or 0)) * 24 + (h or 0)
                    end
                end
                entries[#entries + 1] = {
                    key = k, name = Ambiguate and Ambiguate(name, "short") or name,
                    class = (rec and rec.class) or classFile, level = level or (rec and rec.level),
                    online = online and true or false, lastOnline = lastOnline, rec = rec,
                }
            end
        end
    end
    local adopt = {}
    for k, rec in pairs(data) do   -- people who left the guild but still have data
        if not seen[k] then
            -- an old record saved under a first name only ("mooman") belongs to the one member whose
            -- name starts with it ("mooman raintotem"): fold it in instead of listing them twice
            local owner
            for _, e in ipairs(entries) do
                if not e.gone and e.key:sub(1, #k + 1) == k .. " " then
                    if owner then owner = false break end
                    owner = e
                end
            end
            if owner then
                if not owner.rec then
                    owner.rec = rec
                    owner.class = owner.class or rec.class
                    adopt[#adopt + 1] = { owner.key, rec }
                end
                data[k] = nil   -- clearing a field while looping is allowed
            else
            entries[#entries + 1] = { key = k, name = rec.name or k, class = rec.class, level = rec.level, rec = rec, gone = true }
            end
        end
    end
    for _, a in ipairs(adopt) do data[a[1]] = data[a[1]] or a[2] end
    local q = frame and frame.search:GetText():lower() or ""
    if q ~= "" then
        for i = #entries, 1, -1 do
            if not entries[i].name:lower():find(q, 1, true) then table.remove(entries, i) end
        end
    end
    wipe(stash)
    -- Alts sit under their main (unless you're searching), and the main shows a +N
    for _, e in ipairs(entries) do e.mainKey, e.altCount = e.key, 0 end
    if ns.Alts then
        local byKey = {}
        for _, e in ipairs(entries) do byKey[e.key] = e end
        for _, e in ipairs(entries) do
            local mk = ns.Alts.MainOf(e.key)
            if mk ~= e.key and byKey[mk] then
                e.mainKey = mk
                byKey[mk].altCount = byKey[mk].altCount + 1
            end
        end
        if ns.db.groupAlts ~= false and q == "" then
            -- the main's row stands for the whole group, so it shows everyone's gold added up
            for _, e in ipairs(entries) do
                if e.mainKey == e.key and e.altCount > 0 then
                    local total, shared, size = GroupGold(e.key, data)
                    if shared > 0 then
                        e.rowGold, e.goldPartial = total, shared < size
                    end
                end
            end
            -- the main's row stands for the whole group, so it shows Online while any of their characters is online
            local byKey2 = {}
            for _, e in ipairs(entries) do byKey2[e.key] = e end
            for _, e in ipairs(entries) do
                if e.online and e.mainKey ~= e.key and byKey2[e.mainKey] then byKey2[e.mainKey].groupOnline = e.name end
            end
            -- when the main is not on but one of their characters is, that online character stands for the group: it takes
            -- the +N and the group's gold, and the main's own row is not shown
            local hide = {}
            for _, e in ipairs(entries) do
                if e.mainKey == e.key and e.altCount > 0 and not e.online and e.groupOnline then
                    for _, a in ipairs(entries) do
                        if a.mainKey == e.key and a.key ~= e.key and a.online then
                            a.altCount, a.rowGold, a.goldPartial = e.altCount, e.rowGold, e.goldPartial
                            hide[e] = true
                            stash[e.mainKey] = stash[e.mainKey] or {}
                            table.insert(stash[e.mainKey], e)
                            break
                        end
                    end
                end
            end
            for i = #entries, 1, -1 do
                if hide[entries[i]] then table.remove(entries, i) end
            end
            -- an alt who is online right now keeps their own row, so nobody online is hidden behind their main
            for i = #entries, 1, -1 do
                local a = entries[i]
                if a.mainKey ~= a.key and not a.online then
                    stash[a.mainKey] = stash[a.mainKey] or {}
                    table.insert(stash[a.mainKey], a)
                    table.remove(entries, i)
                end
            end
        end
    end
    for _, e in ipairs(entries) do
        if e.rowGold == nil then e.rowGold = ShownGold(e.rec) end
    end
    -- Column sort. Missing values (no data, gold not shared) always sink to the bottom.
    local function val(e)
        if sortBy == "name" then return e.name:lower()
        elseif sortBy == "class" then return ClassName(e.class):lower()
        elseif sortBy == "level" then return e.level
        elseif sortBy == "ilvl" then return e.rec and e.rec.ilvl
        elseif sortBy == "gold" then return e.rowGold
        elseif sortBy == "seen" then
            if e.gone then return nil end
            return (e.online or e.groupOnline) and -1 or e.lastOnline   -- smaller = more recently online
        end
    end
    table.sort(entries, function(a, b)
        local va, vb = val(a), val(b)
        if va ~= vb then
            if va == nil then return false end
            if vb == nil then return true end
            if sortAsc then return va < vb else return va > vb end
        end
        return a.name < b.name
    end)
    -- an online alt sits right under its main, so the group shows who is on
    if ns.Alts and ns.db.groupAlts ~= false and q == "" then
        local present, under, rest = {}, {}, {}
        for _, e in ipairs(entries) do present[e.key] = true end
        for _, e in ipairs(entries) do
            if e.mainKey ~= e.key and present[e.mainKey] then
                under[e.mainKey] = under[e.mainKey] or {}
                table.insert(under[e.mainKey], e)
                e.indent = true
            else
                rest[#rest + 1] = e
            end
        end
        wipe(entries)
        for _, e in ipairs(rest) do
            entries[#entries + 1] = e
            for _, a in ipairs(under[e.key] or {}) do entries[#entries + 1] = a end
            -- an expanded head shows the rest of its group (the offline characters) as a tree under it
            if (e.altCount or 0) > 0 and not e.indent then
                e.head = true
                local more = stash[e.mainKey]
                if expanded[e.mainKey] and more then
                    table.sort(more, function(a, b) return a.name < b.name end)
                    for _, a in ipairs(more) do
                        if a.key ~= e.key then
                            a.indent, a.stashed = true, true
                            entries[#entries + 1] = a
                        end
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Detail panel
---------------------------------------------------------------------------
local function ShowDetail(e)
    selected = e and e.key
    local d = frame.detail
    if not e then
        d.title:SetText("Select a guild member")
        d.sub:SetText("")
        d.updated:SetText("")
        d.total:SetText("")
    else
        d.title:SetText("|c" .. ClassHex(e.class) .. e.name .. "|r")
        local rec = e.rec
        local cls = e.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class] or e.class) or ""
        local gold = ""
        if rec and rec.gold then
            gold = "   " .. GoldText(rec.gold)
            if rec.source == "self" and Hidden(rec, "M") then gold = gold .. " |cff888888(not shared)|r" end
        end
        d.sub:SetText(("Level %s %s%s%s"):format(e.level or "?", cls,
            (rec and rec.ilvl and rec.ilvl > 0) and ("   |cffffd100Item level " .. rec.ilvl .. "|r") or "", gold))
        if ns.Alts and #ns.Alts.GroupOf(e.key) > 1 then
            local total, shared, size = GroupGold(e.key, A.GuildTable() or {})
            if shared > 0 then
                local t = "|cff55ccffAll characters|r  " .. GoldText(total)
                if shared < size then t = t .. "\n|cff888888" .. shared .. " of " .. size .. " share their gold|r" end
                d.total:SetText(t)
            else d.total:SetText("") end
        else d.total:SetText("") end
        if rec then
            local how = rec.source == "self" and "you" or rec.source == "inspect" and "your inspect" or "their Guildie"
            local note = ""
            if rec.hidden and rec.hidden:find("[GTP]") then
                local parts = {}
                if Hidden(rec, "G") then parts[#parts + 1] = "gear" end
                if Hidden(rec, "T") then parts[#parts + 1] = "talents" end
                if Hidden(rec, "P") then parts[#parts + 1] = "professions" end
                note = rec.source == "self" and ("   |cffff9933You're hiding: " .. table.concat(parts, ", ") .. "|r")
                    or ("   |cffff9933Hidden: " .. table.concat(parts, ", ") .. "|r")
            end
            d.updated:SetText(("|cff888888Updated %s ago, from %s|r%s"):format(Age(rec.time), how, note))
        else
            d.updated:SetText("|cff888888No data yet. It fills in when they run Guildie, or when you inspect them.|r")
        end
    end

    -- the same player's other characters, as buttons you can click through
    for _, b in ipairs(d.altBtns) do b:Hide() end
    d.altsLabel:SetText("")
    local group = (e and ns.Alts) and ns.Alts.GroupOf(e.key) or {}
    if e and #group > 1 then
        d.altsLabel:SetText("Also plays:")
        local n = 0
        for _, k in ipairs(group) do
            if k ~= e.key and n < #d.altBtns then
                n = n + 1
                local b, ent = d.altBtns[n], EntryFor(k)
                b.key = k
                local sh = ent and A.ProfShort and A.ProfShort(ent.rec) or ""
                b.text:SetText((ent and ("|c" .. ClassHex(ent.class) .. ent.name .. "|r") or k) .. (sh ~= "" and ("  |cff9a9a9a" .. sh .. "|r") or ""))
                b.text:SetWidth(0)
                b:SetWidth(math.max(60, b.text:GetStringWidth() + 14))
                b:Show()
            end
        end
        -- keep the row inside the window: shrink the buttons (names get cut with ...) when they would run off
        local avail = (d:GetWidth() or 480) - (d.altsLabel:GetStringWidth() or 60) - 12
        local total, shown = 0, {}
        for i = 1, #d.altBtns do
            local b = d.altBtns[i]
            if b:IsShown() then shown[#shown + 1] = b total = total + b:GetWidth() + 4 end
        end
        if total > avail and #shown > 0 then
            local each = math.max(34, math.floor(avail / #shown) - 4)
            for _, b in ipairs(shown) do
                if b:GetWidth() > each then b:SetWidth(each) end
                b.text:SetWordWrap(false)
                b.text:SetWidth(b:GetWidth() - 6)
            end
        end
    end

    local rec = e and e.rec
    local profs = {}
    for _, p in ipairs(rec and rec.professions or {}) do
        local name, rank, max, icon = p:match("^([^:]+):(%d+):(%d+):(%d+)$")
        if name then
            icon = tonumber(icon)
            local color = (tonumber(rank) >= tonumber(max) and tonumber(max) > 0) and "|cff55ff55" or "|cffffd100"
            profs[#profs + 1] = ((icon and icon > 0) and ("|T" .. icon .. ":14:14:0:0|t ") or "")
                .. name .. " " .. color .. rank .. "/" .. max .. "|r"
        end
    end
    if not rec then
        d.profs:SetText("")
    elseif Hidden(rec, "P") and rec.source ~= "self" then
        d.profs:SetText("|cff888888Professions hidden by this player.|r")
    elseif #profs > 0 then
        d.profs:SetText(table.concat(profs, "    "))
    elseif rec.source == "inspect" then
        d.profs:SetText("|cff888888Professions aren't visible by inspecting. They show once this player runs Guildie.|r")
    else
        d.profs:SetText("|cff888888No professions.|r")
    end

    for _, b in ipairs(slotButtons) do
        local str = rec and rec.items and rec.items[b.slot]
        b.str = str
        if str then
            local _, name, _, quality, icon = ItemInfo(str)
            b.icon:SetTexture(icon or 134400)
            b.icon:SetDesaturated(false)
            b.text:SetText(name or "|cff888888Loading...|r")
            b.text:SetTextColor(QualityColor(quality))
        else
            b.icon:SetTexture(nil)
            local label = (Hidden(rec, "G") and rec.source ~= "self") and "Hidden" or SLOT_LABEL[b.slot]
            b.text:SetText("|cff555555" .. label .. "|r")
        end
    end

    local talents = rec and rec.talents or {}
    for i, b in ipairs(talentButtons) do
        local t = talents[i]
        if t then
            local spellID, rank = t:match("^(%d+)%.(%d+)$")
            b.spellID = tonumber(spellID)
            b.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(b.spellID) or 134400)
            b.rank:SetText((tonumber(rank) or 1) > 1 and rank or "")
            b:Show()
        else
            b.spellID = nil
            b:Hide()
        end
    end
    d.talentHeader:SetText(("Talents |cff888888(%d)|r"):format(#talents))
    d.noTalents:SetText((Hidden(rec, "T") and rec.source ~= "self") and "Talents hidden by this player." or "No talent data.")
    d.noTalents:SetShown(#talents == 0)

    d.loadout.value = rec and rec.loadout or ""
    d.loadout:SetText(d.loadout.value)
    d.loadout:SetCursorPosition(0)
    d.copy:SetEnabled(rec and rec.loadout ~= nil)
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------
local function RefreshList()
    if not frame or not frame:IsShown() then return end
    BuildEntries()
    offset = math.max(0, math.min(offset, #entries - ROWS))
    for i, row in ipairs(rows) do
        local e = entries[i + offset]
        row.entry = e
        if e then
            local nx = entries[i + offset + 1]
            local last = e.indent and not (nx and nx.indent)
            row.vl:SetShown(e.indent and true or false)
            row.hl:SetShown(e.indent and true or false)
            row.vl:ClearAllPoints()
            row.vl:SetPoint("TOP", row, "TOPLEFT", 10, 0)
            row.vl:SetPoint("BOTTOM", row, last and "LEFT" or "BOTTOMLEFT", 10, 0)
            row.tog:SetShown(e.head and true or false)
            if e.head then
                local ex = expanded[e.mainKey]
                row.tog:SetNormalTexture(ex and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
            end
            local hex = ClassHex(e.class)
            row.name:SetText((e.rec and "|c" .. hex or "|cff777777") .. e.name .. "|r"
                .. ((e.altCount or 0) > 0 and (" |cff888888+" .. e.altCount .. "|r") or ""))
            row.class:SetText("|c" .. hex .. ClassName(e.class) .. "|r")
            row.level:SetText(e.level or "")
            local il = e.rec and e.rec.ilvl
            row.ilvl:SetText((il and il > 0) and ("|cffffd100" .. il .. "|r") or "|cff555555-|r")
            local g = e.rowGold
            row.gold:SetText(g and (GoldShort(g) .. (e.goldPartial and "|cff888888*|r" or "")) or "|cff555555-|r")
            row.seen:SetText(SeenText(e))
            row.sel:SetShown(e.key == selected)
            row:Show()
        else
            row:Hide()
            row.vl:Hide() row.hl:Hide() row.tog:Hide()
        end
    end
    local withData = 0
    for _, e in ipairs(entries) do if e.rec then withData = withData + 1 end end
    frame.count:SetText(("%d members, %d with data"):format(#entries, withData))

    if frame.gw then
        local G = ns.GamerWords
        if G and G.Enabled() then
            frame.gw.text:SetText("|cffff8844Gamer words:|r |cffffffff" .. Commas(G.Total()) .. "|r")
        else
            frame.gw.text:SetText("|cff777777Gamer words: off|r")
        end
    end

    local s = A.stats
    frame.sync:SetText(("Sync: sent %d, |cff55ff55ok %d|r, |cffff5555failed %d|r   last result: |cffffd100%s|r   received: %d"):format(
        s.sent, s.ok, s.failed, s.lastResult, s.received))

    if selected then
        for _, e in ipairs(entries) do if e.key == selected then ShowDetail(e) break end end
    end
end
ns.RefreshArmory = RefreshList

local pending = false
A.OnDataChanged = function()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function() pending = false RefreshList() end)
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
local function Label(parent, font, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    if text then fs:SetText(text) end
    return fs
end

local function Build()
    local f = ns.WinLook.NewWindow("GuildieArmoryFrame")
    local title = f.TitleText or Label(f, "GameFontHighlight")
    if not f.TitleText then title:SetPoint("TOP", 0, -5) end
    title:SetText("|cff33ff99Guildie|r Armory")

    f:SetSize(W, H)
    if ns.WinLook then ns.WinLook.Attach("armory", f) end
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "GuildieArmoryFrame")
    frame = f

    -- Search + sort
    local search = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    search:SetSize(LIST_W - 16 - 152, 20)
    search:SetPoint("TOPLEFT", 20, -56)
    search:SetAutoFocus(false)
    search:SetScript("OnTextChanged", function() offset = 0 RefreshList() end)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local hint = Label(search, "GameFontDisableSmall", "Search")
    hint:SetPoint("LEFT", 4, 0)
    search:HookScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)
    f.search = search

    -- Gamer word counter, to the right of the search bar
    local gw = CreateFrame("Frame", nil, f)
    gw:SetSize(146, 20)
    gw:SetPoint("LEFT", search, "RIGHT", 6, 0)
    gw:EnableMouse(true)
    gw.text = Label(gw, "GameFontNormalSmall")
    gw.text:SetPoint("RIGHT", 0, 0)
    gw.text:SetJustifyH("RIGHT")
    gw:SetScript("OnEnter", function(self)
        local G = ns.GamerWords
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Gamer words", 1, 1, 1)
        GameTooltip:AddLine("Profanity and slurs seen in guild chat, including what guildmates saw while you were offline.", 0.85, 0.85, 0.85, true)
        if G then
            GameTooltip:AddLine(("This session: %s     Total: %s"):format(Commas(G.session), Commas(G.Total())), 1, 0.82, 0)
        end
        GameTooltip:AddLine("Only a number per hour is kept and shared: never which word, and never who said it. You can stop sharing in Guildie settings.", 0.6, 0.6, 0.6, true)
        GameTooltip:AddLine("Turn it off in Guildie settings. /guildie words reset starts over.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    gw:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.gw = gw

    -- Column layout: key, header, x, width, justify, default direction (true = ascending)
    local COLS = {
        { "name",  "Name",  6,   150, "LEFT",  true  },
        { "class", "Class", 160, 76,  "LEFT",  true  },
        { "level", "Lvl",   238, 30,  "RIGHT", false },
        { "ilvl",  "iLvl",  272, 40,  "RIGHT", false },
        { "gold",  "Gold",  316, 88,  "RIGHT", false },
        { "seen",  "Seen",  408, 66,  "RIGHT", true  },
    }
    local ARROW_DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-2|t"
    local ARROW_UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:2|t"
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 14, -82)
    header:SetSize(LIST_W, 18)
    local hbg = header:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(1, 0.82, 0, 0.08)
    local headButtons = {}
    local function UpdateHeaders()
        for _, hb in ipairs(headButtons) do
            local active = hb.key == sortBy
            local arrow = active and (sortAsc and ARROW_UP or ARROW_DOWN) or ""
            hb.label:SetText((active and "|cffffd100" or "|cffaaaaaa") .. hb.title .. "|r" .. arrow)
        end
    end
    for _, c in ipairs(COLS) do
        local hb = CreateFrame("Button", nil, header)
        hb:SetPoint("LEFT", c[3], 0)
        hb:SetSize(c[4], 18)
        hb.key, hb.title, hb.defaultAsc = c[1], c[2], c[6]
        hb.label = Label(hb, "GameFontNormalSmall")
        hb.label:SetPoint(c[5])
        hb.label:SetJustifyH(c[5])
        hb:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        hb:SetScript("OnClick", function(self)
            if sortBy == self.key then sortAsc = not sortAsc else sortBy, sortAsc = self.key, self.defaultAsc end
            offset = 0
            UpdateHeaders()
            RefreshList()
        end)
        hb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Sort by " .. self.title:lower(), 1, 1, 1)
            GameTooltip:AddLine("Click again to reverse.", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        headButtons[#headButtons + 1] = hb
    end
    UpdateHeaders()

    -- List rows
    local list = CreateFrame("Frame", nil, f)
    list:SetPoint("TOPLEFT", 14, -102)
    list:SetSize(LIST_W, ROWS * ROW_H)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, math.min(offset - delta * 3, #entries - ROWS))
        RefreshList()
    end)
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetSize(LIST_W, ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetColorTexture(1, 0.82, 0, 0.15)
        for _, c in ipairs(COLS) do
            local fs = Label(r, "GameFontHighlightSmall")
            fs:SetPoint("LEFT", c[3], 0)
            fs:SetWidth(c[4])
            fs:SetJustifyH(c[5])
            fs:SetWordWrap(false)
            r[c[1]] = fs
        end
        r.name:ClearAllPoints()
        r.name:SetPoint("LEFT", 22, 0)
        r.name:SetWidth(134)
        -- tree connector: a vertical line down the left and a short tick into the name
        r.vl = r:CreateTexture(nil, "ARTWORK")
        r.vl:SetColorTexture(0.55, 0.55, 0.55, 0.8)
        r.vl:SetWidth(1)
        r.hl = r:CreateTexture(nil, "ARTWORK")
        r.hl:SetColorTexture(0.55, 0.55, 0.55, 0.8)
        r.hl:SetSize(8, 1)
        r.hl:SetPoint("LEFT", r, "LEFT", 10, 0)
        -- plus/minus button on the head of a group
        r.tog = CreateFrame("Button", nil, r)
        r.tog:SetSize(14, 14)
        r.tog:SetPoint("LEFT", 3, 0)
        r.tog:SetScript("OnClick", function(self)
            local e = r.entry
            if e and e.head then
                expanded[e.mainKey] = not expanded[e.mainKey] or nil
                RefreshList()
            end
        end)
        r.tog:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Show or hide this player's other characters")
            GameTooltip:Show()
        end)
        r.tog:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if self.entry then ShowDetail(self.entry) RefreshList() end
        end)
        rows[i] = r
    end
    f.count = Label(f, "GameFontDisableSmall")
    f.count:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 6, -6)

    -- Divider
    local div = f:CreateTexture(nil, "ARTWORK")
    div:SetColorTexture(1, 0.82, 0, 0.25)
    div:SetWidth(1)
    div:SetPoint("TOPLEFT", LIST_W + 22, -56)
    div:SetPoint("BOTTOMLEFT", LIST_W + 22, 40)

    -- Detail panel
    local d = CreateFrame("Frame", nil, f)
    d:SetPoint("TOPLEFT", LIST_W + 34, -56)
    d:SetPoint("BOTTOMRIGHT", -16, 40)
    f.detail = d
    d.title = Label(d, "GameFontNormalLarge")
    d.title:SetPoint("TOPLEFT", 0, 0)
    -- combined gold of all of a player's characters, kept inside the panel's right edge
    d.total = Label(d, "GameFontHighlightSmall")
    d.total:SetPoint("TOPRIGHT", d, "TOPRIGHT", 0, -1)
    d.total:SetJustifyH("RIGHT")
    d.sub = Label(d, "GameFontHighlight")
    d.sub:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    d.updated = Label(d, "GameFontHighlightSmall")
    d.updated:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", 0, -3)
    d.profs = Label(d, "GameFontHighlightSmall")
    d.profs:SetPoint("TOPLEFT", d.updated, "BOTTOMLEFT", 0, -6)
    d.profs:SetPoint("RIGHT", d, "RIGHT", 0, 0)
    d.profs:SetJustifyH("LEFT")
    d.altsLabel = Label(d, "GameFontHighlightSmall")
    d.altsLabel:SetPoint("TOPLEFT", 0, -84)
    d.altBtns = {}
    for i = 1, 6 do
        local b = CreateFrame("Button", nil, d)
        b:SetHeight(18)
        b.text = Label(b, "GameFontHighlightSmall")
        b.text:SetPoint("CENTER")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        if i == 1 then b:SetPoint("LEFT", d.altsLabel, "RIGHT", 6, 0)
        else b:SetPoint("LEFT", d.altBtns[i - 1], "RIGHT", 4, 0) end
        b:SetScript("OnClick", function(self)
            local ent = EntryFor(self.key)
            if ent then ShowDetail(ent) RefreshList() end
        end)
        b:Hide()
        d.altBtns[i] = b
    end

    -- Gear: two columns
    local colW = 235
    for i, slot in ipairs(A.SLOTS) do
        local col = (i <= 9) and 0 or 1
        local row = (i <= 9) and (i - 1) or (i - 10)
        local b = CreateFrame("Button", nil, d)
        b:SetSize(colW, 26)
        b:SetPoint("TOPLEFT", col * (colW + 8), -104 - row * 28)
        b.slot = slot
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(24, 24)
        b.icon:SetPoint("LEFT")
        local border = b:CreateTexture(nil, "BACKGROUND")
        border:SetColorTexture(0, 0, 0, 0.5)
        border:SetPoint("TOPLEFT", b.icon, -1, 1)
        border:SetPoint("BOTTOMRIGHT", b.icon, 1, -1)
        b.text = Label(b, "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.text:SetPoint("RIGHT", b, "RIGHT", -2, 0)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", function(self)
            if not self.str then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.str)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            if self.str and IsModifiedClick and IsModifiedClick("CHATLINK") and InsertLink then
                local _, _, link = ItemInfo(self.str)
                if link then InsertLink(link) end
            end
        end)
        slotButtons[#slotButtons + 1] = b
    end

    -- Talents
    d.talentHeader = Label(d, "GameFontNormal")
    d.talentHeader:SetPoint("TOPLEFT", 0, -104 - 9 * 28 - 6)
    d.noTalents = Label(d, "GameFontDisableSmall", "No talent data.")
    d.noTalents:SetPoint("TOPLEFT", d.talentHeader, "BOTTOMLEFT", 0, -6)
    local perRow, size = 17, 26
    for i = 1, 51 do
        local b = CreateFrame("Button", nil, d)
        b:SetSize(size, size)
        b:SetPoint("TOPLEFT", d.talentHeader, "BOTTOMLEFT", ((i - 1) % perRow) * (size + 2), -4 - math.floor((i - 1) / perRow) * (size + 2))
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.rank = Label(b, "NumberFontNormalSmall")
        b.rank:SetPoint("BOTTOMRIGHT", 1, 0)
        b:SetScript("OnEnter", function(self)
            if not self.spellID then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide()
        talentButtons[i] = b
    end

    -- Loadout string
    local lo = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    lo:SetSize(360, 20)
    lo:SetPoint("BOTTOMLEFT", 6, 4)
    lo:SetAutoFocus(false)
    lo:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    lo:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    lo:SetScript("OnTextChanged", function(self, user)   -- read-only: undo typing
        if user then self:SetText(self.value or "") self:HighlightText() end
    end)
    d.loadout = lo
    local loLabel = Label(d, "GameFontDisableSmall", "Talent loadout string")
    loLabel:SetPoint("BOTTOMLEFT", lo, "TOPLEFT", -4, 2)
    local copy = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    copy:SetSize(110, 22)
    copy:SetPoint("LEFT", lo, "RIGHT", 8, 0)
    copy:SetText("Copy")
    copy:SetScript("OnClick", function()
        lo:SetFocus()
        lo:HighlightText()
        ns.Print("Loadout selected: press Ctrl+C, then paste it into Import in your talent window.")
    end)
    d.copy = copy

    -- Footer
    f.sync = Label(f, "GameFontHighlightSmall")
    f.sync:SetPoint("BOTTOMLEFT", 20, 16)
    local test = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    test:SetSize(90, 22)
    test:SetPoint("BOTTOMRIGHT", -16, 10)
    test:SetText("Sync Test")
    test:SetScript("OnClick", function() A.SyncTest() end)
    local share = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    share:SetSize(100, 22)
    share:SetPoint("RIGHT", test, "LEFT", -6, 0)

    -- Privacy: what you volunteer to your guild
    local priv = CreateFrame("Frame", nil, f, "BackdropTemplate")
    priv:SetSize(270, 202)
    priv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 38)
    priv:SetFrameLevel(f:GetFrameLevel() + 20)
    if priv.SetBackdrop then
        priv:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        priv:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
        priv:SetBackdropBorderColor(1, 0.82, 0, 0.5)
    end
    priv:EnableMouse(true)
    priv:Hide()
    local ph = Label(priv, "GameFontNormal", "Share with my guild")
    ph:SetPoint("TOPLEFT", 10, -10)
    local opts = {
        { "shareGear", "Gear and item level" },
        { "shareTalents", "Talents and loadout" },
        { "shareProfessions", "Professions" },
        { "shareGold", "Gold on hand" },
        { "shareRecipes", "Recipes (for the Crafters tab)" },
        { "linkAlts", "Link my characters as alts" },
    }
    priv.checks = {}
    for i, o in ipairs(opts) do
        local cb = CreateFrame("CheckButton", nil, priv, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", 8, -28 - (i - 1) * 26)
        if cb.text then cb.text:SetText("") end
        if cb.Text then cb.Text:SetText("") end
        local l = Label(cb, "GameFontHighlight", o[2])
        l:SetPoint("LEFT", cb, "RIGHT", 4, 1)
        cb:SetHitRectInsets(0, -(l:GetStringWidth() + 8), 0, 0)
        cb.key = o[1]
        cb:SetScript("OnClick", function(self)
            ns.db[self.key] = self:GetChecked() and true or false
            ns.Fire("privacy", self.key)
            -- re-share now so guildmates' copies reflect the change (hidden data gets cleared)
            A.Broadcast(true)
            RefreshList()
        end)
        priv.checks[#priv.checks + 1] = cb
    end
    priv:SetScript("OnShow", function(self)
        for _, cb in ipairs(self.checks) do
            if cb.key == "shareGold" or cb.key == "linkAlts" then cb:SetChecked(ns.db[cb.key] == true)
            else cb:SetChecked(ns.db[cb.key] ~= false) end
        end
    end)
    local privBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    privBtn:SetSize(90, 22)
    privBtn:SetPoint("RIGHT", share, "LEFT", -6, 0)
    privBtn:SetText("Privacy")
    privBtn:SetScript("OnClick", function() priv:SetShown(not priv:IsShown()) end)
    f:HookScript("OnHide", function() priv:Hide() end)
    share:SetText("Share Mine")
    share:SetScript("OnClick", function()
        A.Broadcast(true)
        local sent, missing, needLink = A.BroadcastAlts()
        local msg = "Shared your gear and talents with the guild."
        if needLink then msg = msg .. " To share your other characters too, tick \"Link my characters as alts\" under Privacy."
        elseif sent and sent > 0 then msg = msg .. (" Also shared %d of your other characters (as last saved when you played them)."):format(sent) end
        if missing and #missing > 0 then msg = msg .. " Log into " .. table.concat(missing, ", ") .. " once so it can be shared." end
        ns.Print(msg)
    end)

    f:SetScript("OnShow", function()
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        if currentTab == "roster" then RefreshList() else ShowTab(currentTab) end
    end)
    pcall(f.RegisterEvent, f, "GET_ITEM_INFO_RECEIVED")
    pcall(f.RegisterEvent, f, "GUILD_ROSTER_UPDATE")
    f:SetScript("OnEvent", function() A.OnDataChanged() end)

    -- "Group alts" switch under the list
    local grp = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    grp:SetSize(22, 22)
    grp:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", -96, -2)
    if grp.text then grp.text:SetText("") end
    if grp.Text then grp.Text:SetText("") end
    local gl = Label(grp, "GameFontHighlightSmall", "Group alts")
    gl:SetPoint("LEFT", grp, "RIGHT", 2, 1)
    grp:SetHitRectInsets(0, -70, 0, 0)
    grp:SetChecked(ns.db.groupAlts ~= false)
    grp:SetScript("OnClick", function(self)
        ns.db.groupAlts = self:GetChecked() and true or false
        RefreshList()
    end)

    -- Tabs: the roster (this window's own list) plus one panel per module. A tab that fails to
    -- build is reported once and left out, instead of taking the whole window down.
    local rosterWidgets = { search, f.gw, header, list, f.count, div, d, grp }
    local panels, tabButtons, tabs = {}, {}, { { key = "roster", label = "Roster" } }
    for _, t in ipairs(ns.armoryTabs) do
        local ok, panel = pcall(t.build, f)
        if ok and panel then
            panel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -54)
            panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 40)
            panel:Hide()
            panels[t.key] = panel
            tabs[#tabs + 1] = t
        else
            ns.ReportError("the " .. t.label .. " tab", panel)
        end
    end

    ShowTab = function(key)
        if key ~= "roster" and not panels[key] then key = "roster" end
        currentTab = key
        for _, w in ipairs(rosterWidgets) do w:SetShown(key == "roster") end
        for k, pnl in pairs(panels) do pnl:SetShown(k == key) end
        for k, b in pairs(tabButtons) do
            if k == key then b:LockHighlight() else b:UnlockHighlight() end
        end
        if key == "roster" then
            RefreshList()
        else
            for _, t in ipairs(tabs) do
                if t.key == key and t.onShow then
                    local ok, err = pcall(t.onShow, panels[key])
                    if not ok then ns.ReportError("the " .. t.label .. " tab", err) end
                end
            end
        end
    end

    local tx = 14
    for _, t in ipairs(tabs) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(96, 22)
        b:SetPoint("TOPLEFT", tx, -28)
        b:SetText(t.label)
        b:SetScript("OnClick", function() ShowTab(t.key) end)
        tabButtons[t.key] = b
        tx = tx + 100
    end
    tabButtons.roster:LockHighlight()

    ShowDetail(nil)
    f:Hide()
end

function ns.OpenArmoryTab(key)
    if not frame then Build() end
    frame:Show()
    ShowTab(key or "roster")
end

function ns.ToggleArmory()
    if not frame then Build() end
    frame:SetShown(not frame:IsShown())
end
