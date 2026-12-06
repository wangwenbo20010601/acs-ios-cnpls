local descriptions = GameMain:GetMod("ACSCnplsNativeDescriptions")
local changed = {}

local function language()
    local manager = CS.TFMgr and CS.TFMgr.Instance
    if not manager then return end
    local ok, name = pcall(function() return manager.Language end)
    if ok and type(name) == "string" and name ~= "" then return name end
    ok, name = pcall(function() return manager.lan end)
    if ok then return name end
end

local function matchesOriginal(text, entry, locale)
    if type(text) ~= "string" then return false end
    local normalized = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    normalized = normalized:gsub("^[ \t\n\r\f\v]+", ""):gsub("[ \t\n\r\f\v]+$", "")
    local originalLength = #normalized == entry.originalLength
    local localizedLength = locale == "cnpls" and #normalized == entry.localizedLength
    if not originalLength and not localizedLength then return false end
    local checksum = 5381
    for index = 1, #normalized do
        checksum = (checksum * 33 + normalized:byte(index)) % 4294967296
    end
    return originalLength and checksum == entry.originalChecksum
        or localizedLength and checksum == entry.localizedChecksum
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

local function applyField(definition, field, entry, locale)
    local previous = definition[field]
    if not matchesOriginal(previous, entry, locale) then return end
    definition[field] = entry.refined
    changed[#changed + 1] = {
        definition = definition,
        field = field,
        previous = previous,
        applied = entry.refined
    }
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

local function isCharacterCategory(category)
    return category == "Feature" or category == "Experience"
end

local function characterDefinitions(engine, category)
    local npc = engine.NpcMgr.Instance
    if category == "Feature" then return npc.FeatureMgr:GetMapFeatureDefs() end
    return npc.ExperienceMgr.m_mapcExperienceDefs
end

local function byId(dictionary, id)
    return dictionary[id]
end

local function applyCategory(engine, category, entries, locale)
    local dictionary
    if isCharacterCategory(category) then
        local ok, definitions = pcall(characterDefinitions, engine, category)
        if not ok or not definitions then return end
        dictionary = definitions
    end
    for id, fields in pairs(entries) do
        local ok, definition
        if dictionary then
            ok, definition = pcall(byId, dictionary, id)
        else
            ok, definition = pcall(nativeDefinition, engine, category, id)
        end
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

local function apply(characterOnly)
    local locale = language()
    if (locale ~= "cn" and locale ~= "cnpls") or not descriptions.catalog then return end
    local engine = CS.XiaWorld
    for category, entries in pairs(descriptions.catalog) do
        if isCharacterCategory(category) or (not characterOnly and locale == "cn") then
            applyCategory(engine, category, entries, locale)
        end
    end
end

function descriptions:OnInit()
    -- Character definitions can already be available on the initial selection screen.
    apply(true)
end

function descriptions:OnEnter()
    -- Retry once the native managers are ready, including when changing saves.
    restore()
    apply(false)
end

function descriptions:OnLeave()
    restore()
end
