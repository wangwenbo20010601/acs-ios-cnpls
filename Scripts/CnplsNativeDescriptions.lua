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

local function matchesOriginal(text, entry)
    if type(text) ~= "string" then return false end
    local normalized = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    normalized = normalized:gsub("^[ \t\n\r\f\v]+", ""):gsub("[ \t\n\r\f\v]+$", "")
    if #normalized ~= entry.originalLength then return false end
    local checksum = 5381
    for index = 1, #normalized do
        checksum = (checksum * 33 + normalized:byte(index)) % 4294967296
    end
    return checksum == entry.originalChecksum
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

local function applyField(definition, field, entry)
    local previous = definition[field]
    if not matchesOriginal(previous, entry) then return end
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

function descriptions:OnEnter()
    -- OnEnter follows construction of the native managers and runs again on a save load.
    restore()
    if language() ~= "cn" or not self.catalog then return end
    local engine = CS.XiaWorld
    for category, entries in pairs(self.catalog) do
        for id, fields in pairs(entries) do
            local ok, definition = pcall(nativeDefinition, engine, category, id)
            if ok and definition then
                local found, definitionId = pcall(function() return definition.Name end)
                if found and definitionId == id then
                    for field, entry in pairs(fields) do
                        pcall(applyField, definition, field, entry)
                    end
                end
            end
        end
    end
end

function descriptions:OnLeave()
    restore()
end
