local descriptions = GameMain:GetMod("ACSCnplsNativeDescriptions")
local changed = {}
local visibleRows = {}
local characterNames, indexedCatalog, verifiedCharacters = nil, nil, {}
local active, currentLocale, nextPoll, nextRetry, characterReady
local effectsHeading = "【实际影响】"
local characterCategories = {"Feature", "Experience"}

local function language()
    local manager = CS.TFMgr and CS.TFMgr.Instance
    if not manager then return end
    local ok, name = pcall(function() return manager.Language end)
    if ok and type(name) == "string" and name ~= "" then return name end
    ok, name = pcall(function() return manager.lan end)
    if ok then return name end
end

local function isChinese(locale)
    return locale == "cn" or locale == "cnpls" or locale == "cnpls_easy"
end

local function normalize(text)
    return text:gsub("\r\n", "\n"):gsub("\r", "\n")
        :gsub("^[ \t\n\r\f\v]+", ""):gsub("[ \t\n\r\f\v]+$", "")
end

local function checksum(text)
    local checksum = 5381
    for index = 1, #text do
        checksum = (checksum * 33 + text:byte(index)) % 4294967296
    end
    return checksum
end

local function matchesSource(text, entry, locale, prefix)
    if type(text) ~= "string" then return false end
    local normalized = normalize(text)
    local function matches(length, expected)
        if not length or not expected or #normalized < length then return false end
        if #normalized == length then return checksum(normalized) == expected end
        return prefix and normalized:sub(length + 1, length + 1) == "\n"
            and checksum(normalized:sub(1, length)) == expected
    end
    return matches(entry.originalLength, entry.originalChecksum)
        or (locale ~= "cn" and matches(entry.localizedLength, entry.localizedChecksum))
end

local function restoreField(change)
    if change.definition[change.field] == change.applied then
        change.definition[change.field] = change.previous
    end
end

local function restore()
    for index = #changed, 1, -1 do
        pcall(restoreField, changed[index])
        changed[index] = nil
    end
end

local function writeField(definition, field, previous, refined)
    definition[field] = refined
    changed[#changed + 1] = { definition = definition, field = field, previous = previous, applied = refined }
end

local function applyField(definition, field, entry, locale)
    local previous = definition[field]
    if matchesSource(previous, entry, locale) then writeField(definition, field, previous, entry.refined) end
end

local function suffix(entry)
    local heading = entry.refined:find(effectsHeading, 1, true)
    if heading then return "\n\n" .. entry.refined:sub(heading) end
end

local function nativeDefinition(engine, category, id)
    if category == "Esoterica" then
        return engine.EsotericaMgr.Instance:GetEsotericaDef(id, false)
    end
    if category == "Gong" then
        return engine.PracticeMgr.Instance:GetGongDef(id)
    end
    return engine.ThingMgr.Instance:GetDef(engine.g_emThingType[category], id, false)
end

local function applyCategory(engine, category, entries, locale)
    for id, fields in pairs(entries) do
        local ok, definition = pcall(nativeDefinition, engine, category, id)
        if ok and definition then
            local found, definitionId = pcall(function() return definition.Name end)
            if found and definitionId == id then
                for field, entry in pairs(fields) do
                    pcall(applyField, definition, field, entry, locale)
                end
            end
        end
    end
end

local function applyNative(locale)
    if locale ~= "cn" or not descriptions.catalog then return end
    local engine = CS.XiaWorld
    for category, entries in pairs(descriptions.catalog) do
        if category ~= "Feature" and category ~= "Experience" then
            applyCategory(engine, category, entries, locale)
        end
    end
end

local function applyCharacterCategory(category, manager, locale)
    local entries = descriptions.catalog[category]
    if not manager or not entries then return false end
    local found = false
    for id, fields in pairs(entries) do
        local ok, result = pcall(function()
            local def = manager:GetDef(id)
            if not def or def.Name ~= id then return false end
            local entry, old = fields.Desc, def.Desc
            if matchesSource(old, entry, locale) then
                local extra = suffix(entry)
                if extra then
                    if not old:find(effectsHeading, 1, true) then writeField(def, "Desc", old, old .. extra) end
                else
                    writeField(def, "Desc", old, entry.refined)
                end
                verifiedCharacters[entry] = true
            end
            return true
        end)
        found = (ok and result) or found
    end
    return found
end

local function applyCharacters(locale)
    if not isChinese(locale) or not descriptions.catalog then return end
    local npc = CS.XiaWorld.NpcMgr.Instance
    if not npc then return end
    local features = applyCharacterCategory("Feature", npc.FeatureMgr, locale)
    local experiences = applyCharacterCategory("Experience", npc.ExperienceMgr, locale)
    return features and experiences
end

local function titles()
    if indexedCatalog == descriptions.catalog then return characterNames end
    indexedCatalog, characterNames = descriptions.catalog, {}
    for _, category in ipairs(characterCategories) do
        local names = {}
        characterNames[category] = names
        for _, fields in pairs(indexedCatalog[category] or {}) do
            local entry = fields.Desc
            if entry and entry.label and entry.label ~= "" then
                if names[entry.label] == nil then names[entry.label] = entry else names[entry.label] = false end
            end
        end
    end
    return characterNames
end

local function clearRow(row, record)
    if row.isDisposed then return end
    if record.tap then record.listener:Remove(record.tap) end
    if record.refined and row.tooltips == record.refined then row.tooltips = record.previous end
end

local function clearRows(visible)
    for row, record in pairs(visibleRows) do
        if not visible or not visible[row] then
            pcall(clearRow, row, record)
            visibleRows[row] = nil
        end
    end
end

local function child(parent, name)
    if parent and not parent.isDisposed and parent.visible ~= false then
        local component = parent.asCom
        return component and component:GetChild(name)
    end
end

local function refreshList(list, category, locale, visible, root)
    if not list or list.isDisposed or list.visible == false then return end
    local names = titles()[category]
    for index = 0, list.numChildren - 1 do
        local row = list:GetChildAt(index)
        local label = child(row, "title")
        local title = label and label.text
        local entry = title and names[title]
        if entry then
            local status = visibleRows[row]
            local text = row.tooltips
            if status and (status.entry ~= entry or status.text ~= text) then
                clearRow(row, status)
                status, visibleRows[row] = nil, nil
                text = row.tooltips
            end
            if not status and type(text) == "string" and text ~= "" then
                local rich = text:find(effectsHeading, 1, true)
                local extra = suffix(entry)
                if rich or (extra and (matchesSource(text, entry, locale, true)
                    or (category == "Experience" and verifiedCharacters[entry]))) then
                    status = { entry = entry, previous = text }
                    if not rich then
                        status.refined = text .. extra
                        row.tooltips = status.refined
                    end
                    status.text = row.tooltips
                    -- Trait labels are passive. The stock tooltip text is also
                    -- reachable by touch. Experience buttons keep their clicks.
                    if category == "Feature" and row.onClick then
                        status.listener = row.onClick
                        status.tap = function()
                            if visibleRows[row] == status and not row.isDisposed and row.tooltips == status.text then
                                pcall(function() root:ShowTooltips(status.text) end)
                            end
                        end
                        status.listener:Add(status.tap)
                    end
                    visibleRows[row] = status
                end
            end
            visible[row] = true
        end
    end
end

local function refreshCharacterPanels(locale)
    local root = CS.FairyGUI and CS.FairyGUI.GRoot and CS.FairyGUI.GRoot.inst
    local window = root and root:GetTopWindow()
    local pane = window and window.isShowing and window.contentPane
    local visible = {}
    if pane and not pane.isDisposed then
        refreshList(child(child(pane, "NpcInfo"), "n99"), "Feature", locale, visible, root)
        if child(pane, "n67") and child(pane, "entergame") then
            local properties = child(pane, "PropertyPanel")
            refreshList(child(properties, "n37"), "Feature", locale, visible, root)
            refreshList(child(child(properties, "n143"), "n149"), "Experience", locale, visible, root)
        end
    end
    clearRows(visible)
end

local function refresh(locale, full)
    clearRows()
    restore()
    verifiedCharacters = {}
    currentLocale, characterReady, nextRetry = locale, false, nil
    if full then applyNative(locale) end
    if isChinese(locale) then
        local ok, ready = pcall(applyCharacters, locale)
        characterReady = ok and ready
    end
end

function descriptions:OnInit()
    active, nextPoll = true, nil
    refresh(language(), false)
end

function descriptions:OnEnter()
    active, nextPoll = true, nil
    refresh(language(), true)
end

function descriptions:OnRender()
    if not active then return end
    local time = CS.UnityEngine and CS.UnityEngine.Time
    local now = time and time.realtimeSinceStartup
    if type(now) ~= "number" then return end
    if nextPoll and now < nextPoll and now >= nextPoll - 0.2 then return end
    nextPoll = now + 0.2
    local locale = language()
    if locale ~= currentLocale then refresh(locale, true) end
    if not isChinese(locale) or not descriptions.catalog then return end
    if not characterReady and (not nextRetry or now >= nextRetry or now < nextRetry - 1) then
        nextRetry = now + 1
        local ok, ready = pcall(applyCharacters, locale)
        characterReady = ok and ready
    end
    pcall(refreshCharacterPanels, locale)
end

function descriptions:OnLeave()
    active = false
    clearRows()
    restore()
end
