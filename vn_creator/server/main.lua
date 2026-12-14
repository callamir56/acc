local ESX = nil
local callbacksRegistered = false
local saveLocks = {}
local persistFullNeeds
local giveStarterItems

local RESOURCE_NAME = GetCurrentResourceName()

local function log(message)
    print(('[%s] %s'):format(RESOURCE_NAME, message))
end

local function getESX()
    if ESX then return ESX end

    if GetResourceState('es_extended') == 'started' then
        local ok, object = pcall(function()
            return exports['es_extended']:getSharedObject()
        end)
        if ok and object then ESX = object end
    end

    if not ESX then
        TriggerEvent('esx:getSharedObject', function(object)
            ESX = object
        end)
    end

    return ESX
end

local function dbQuery(query, params, callback)
    params = params or {}
    callback = callback or function() end

    if MySQL and MySQL.query then
        MySQL.query(query, params, function(result)
            callback(type(result) == 'table' and result or {}, true)
        end)
        return
    end

    if MySQL and MySQL.Async and MySQL.Async.fetchAll then
        MySQL.Async.fetchAll(query, params, function(result)
            callback(type(result) == 'table' and result or {}, true)
        end)
        return
    end

    if GetResourceState('oxmysql') == 'started' then
        local ok, queryError = pcall(function()
            exports.oxmysql:query(query, params, function(result)
                callback(type(result) == 'table' and result or {}, true)
            end)
        end)
        if not ok then
            log(('oxmysql query failed: %s'):format(tostring(queryError)))
            callback({}, false)
        end
        return
    end

    log('No supported MySQL adapter was found.')
    callback({}, false)
end

local function dbUpdate(query, params, callback)
    params = params or {}
    callback = callback or function() end

    if MySQL and MySQL.update then
        MySQL.update(query, params, function(affectedRows)
            callback(tonumber(affectedRows) or 0, true)
        end)
        return
    end

    if MySQL and MySQL.Async and MySQL.Async.execute then
        MySQL.Async.execute(query, params, function(affectedRows)
            callback(tonumber(affectedRows) or 0, true)
        end)
        return
    end

    if GetResourceState('oxmysql') == 'started' then
        local ok, queryError = pcall(function()
            exports.oxmysql:update(query, params, function(affectedRows)
                callback(tonumber(affectedRows) or 0, true)
            end)
        end)
        if not ok then
            log(('oxmysql update failed: %s'):format(tostring(queryError)))
            callback(0, false)
        end
        return
    end

    log('No supported MySQL adapter was found.')
    callback(0, false)
end

local function trim(value)
    if value == nil then return '' end
    return tostring(value):match('^%s*(.-)%s*$') or ''
end

local function getIdentifier(xPlayer)
    if not xPlayer then return nil end

    if type(xPlayer.getIdentifier) == 'function' then
        local ok, identifier = pcall(xPlayer.getIdentifier)
        if ok and trim(identifier) ~= '' then return trim(identifier) end
    end

    return trim(xPlayer.identifier) ~= '' and trim(xPlayer.identifier) or nil
end

local function addIdentifier(candidates, seen, identifier)
    identifier = trim(identifier)
    if identifier == '' then return end

    local current = identifier
    for _ = 1, 3 do
        if not seen[current] then
            seen[current] = true
            candidates[#candidates + 1] = current
        end

        local stripped = current:gsub('^[^:]+:', '')
        if stripped == current then break end
        current = stripped
    end
end

local function getIdentifierCandidates(source, xPlayer)
    local candidates, seen = {}, {}
    addIdentifier(candidates, seen, getIdentifier(xPlayer))

    if xPlayer and type(xPlayer.get) == 'function' then
        local ok, identifier = pcall(xPlayer.get, 'identifier')
        if ok then addIdentifier(candidates, seen, identifier) end
    end

    for _, identifier in ipairs(GetPlayerIdentifiers(source)) do
        addIdentifier(candidates, seen, identifier)
    end

    return candidates
end

local function fetchUserRows(source, xPlayer, callback)
    local candidates = getIdentifierCandidates(source, xPlayer)
    local exactIndex = 1
    local ambiguousSuffix = false

    local function trySuffix(index)
        local candidate = candidates[index]
        if not candidate then
            callback({}, getIdentifier(xPlayer), not ambiguousSuffix)
            return
        end

        if #candidate < 15 then
            trySuffix(index + 1)
            return
        end

        dbQuery(
            'SELECT id, identifier, skin, firstname, lastname FROM users WHERE identifier LIKE @suffix ORDER BY id DESC',
            { ['@suffix'] = '%' .. candidate },
            function(rows, success)
                if not success then
                    callback({}, getIdentifier(xPlayer), false)
                    return
                end

                if #rows > 0 then
                    local identifiers = {}
                    for _, row in ipairs(rows) do identifiers[tostring(row.identifier)] = true end
                    local distinct = 0
                    for _ in pairs(identifiers) do distinct = distinct + 1 end

                    if distinct == 1 then
                        callback(rows, tostring(rows[1].identifier), true)
                        return
                    end

                    ambiguousSuffix = true
                    log(('Ambiguous Identifier suffix for source %s (%s); refusing to use the wrong character.'):format(
                        tostring(source), candidate
                    ))
                end

                trySuffix(index + 1)
            end
        )
    end

    local function tryExact()
        local candidate = candidates[exactIndex]
        if not candidate then
            trySuffix(1)
            return
        end
        exactIndex = exactIndex + 1

        dbQuery(
            'SELECT id, identifier, skin, firstname, lastname FROM users WHERE identifier = @identifier ORDER BY id DESC',
            { ['@identifier'] = candidate },
            function(rows, success)
                if not success then
                    callback({}, getIdentifier(xPlayer), false)
                    return
                end

                if #rows > 0 then
                    callback(rows, tostring(rows[1].identifier), true)
                    return
                end

                tryExact()
            end
        )
    end

    tryExact()
end

local function hasValidSkin(value)
    if type(value) == 'table' then return next(value) ~= nil end
    if type(value) ~= 'string' then return false end

    local compact = value:gsub('%s', '')
    if compact == '' or compact == '{}' or compact == '[]' or compact == 'null' or compact == 'NULL' then
        return false
    end

    local ok, decoded = pcall(json.decode, value)
    return ok and type(decoded) == 'table' and next(decoded) ~= nil
end

local function decodeSkin(value)
    if type(value) == 'table' and next(value) then return value end
    if not hasValidSkin(value) then return nil end

    local ok, decoded = pcall(json.decode, value)
    return ok and type(decoded) == 'table' and next(decoded) and decoded or nil
end

local function chooseSkin(rows)
    if type(rows) ~= 'table' then return nil end

    local fallback = nil
    for _, row in ipairs(rows) do
        local skin = decodeSkin(row.skin)
        if skin then
            if trim(row.firstname) ~= '' and trim(row.lastname) ~= '' then return skin end
            fallback = fallback or skin
        end
    end

    return fallback
end

local function sanitizeSkin(rawSkin)
    if type(rawSkin) ~= 'table' then return nil, 'Invalid skin data.' end

    local skin, count = {}, 0
    for key, value in pairs(rawSkin) do
        if type(key) ~= 'string' or #key > 64 then
            return nil, 'Invalid skin component name.'
        end

        count = count + 1
        if count > 180 then return nil, 'Too many skin components.' end

        local valueType = type(value)
        if valueType == 'number' then
            if value ~= value or value == math.huge or value == -math.huge or value < -10000 or value > 10000 then
                return nil, 'Invalid skin component value.'
            end
            skin[key] = value
        elseif valueType == 'boolean' then
            skin[key] = value
        elseif valueType == 'string' and #value <= 128 then
            skin[key] = value
        else
            return nil, 'Unsupported skin component value.'
        end
    end

    skin.sex = tonumber(skin.sex) == 1 and 1 or 0
    return skin
end

local function setSkinCache(source, skin)
    pcall(function()
        Player(source).state:set('vn_skin', skin, false)
    end)
end

local function getSkinCache(source)
    local cached = nil
    pcall(function()
        local state = Player(source).state
        if state and type(state.vn_skin) == 'table' and next(state.vn_skin) then cached = state.vn_skin end
    end)
    return cached
end

local function fetchSkin(source, xPlayer, callback)
    fetchUserRows(source, xPlayer, function(rows, matchedIdentifier, success)
        if not success then
            callback(nil, matchedIdentifier, false)
            return
        end

        callback(chooseSkin(rows), matchedIdentifier, true)
    end)
end

RegisterNetEvent('jade_creator:save', function(rawSkin, firstTime)
    local source = source
    if source <= 0 or saveLocks[source] then return end

    local sharedObject = getESX()
    local xPlayer = sharedObject and sharedObject.GetPlayerFromId(source)
    if not xPlayer then return end

    local skin, validationError = sanitizeSkin(rawSkin)
    if not skin then
        TriggerClientEvent('jade_creator:saveResult', source, false, validationError)
        return
    end

    local encodedOk, skinJson = pcall(json.encode, skin)
    if not encodedOk or type(skinJson) ~= 'string' or #skinJson > 30000 then
        TriggerClientEvent('jade_creator:saveResult', source, false, 'Skin data is too large or invalid.')
        return
    end

    saveLocks[source] = true

    fetchUserRows(source, xPlayer, function(rows, matchedIdentifier, lookupSuccess)
        if not lookupSuccess then
            saveLocks[source] = nil
            TriggerClientEvent('jade_creator:saveResult', source, false, 'Could not resolve your character Identifier.')
            return
        end

        if #rows == 0 or not matchedIdentifier then
            saveLocks[source] = nil
            log(('Refused to create a skin-only users row for source %s. Identity row is not ready.'):format(source))
            TriggerClientEvent('jade_creator:saveResult', source, false, 'Your identity row is not ready. Please reconnect and try again.')
            return
        end

        if #rows > 1 then
            log(('WARNING: %d duplicate users rows for %s; updating skin on all of them without deleting data.'):format(
                #rows, matchedIdentifier
            ))
        end

        dbUpdate(
            'UPDATE users SET skin = @skin WHERE identifier = @identifier',
            {
                ['@skin'] = skinJson,
                ['@identifier'] = matchedIdentifier
            },
            function(_, updateSuccess)
                saveLocks[source] = nil

                if not updateSuccess then
                    TriggerClientEvent('jade_creator:saveResult', source, false, 'Could not save character.')
                    return
                end

                setSkinCache(source, skin)
                log(('Skin saved for %s (%d bytes)'):format(matchedIdentifier, #skinJson))
                TriggerClientEvent('jade_creator:applySkin', source, skin)
                TriggerClientEvent('jade_creator:saveResult', source, true, 'Character saved successfully.', skin)
                TriggerEvent('vn_creator:server:skinSaved', source, xPlayer, skin)
                persistFullNeeds(source)
                if firstTime == true then
                    giveStarterItems(source)
                end
            end
        )
    end)
end)

local function registerCallbacks()
    if callbacksRegistered then return end
    callbacksRegistered = true

    ESX.RegisterServerCallback('jade_creator:getSkin', function(source, callback)
        local xPlayer = ESX.GetPlayerFromId(source)
        if not xPlayer then callback(nil) return end

        local cached = getSkinCache(source)
        if cached then callback(cached) return end

        fetchSkin(source, xPlayer, function(skin)
            if skin then setSkinCache(source, skin) end
            callback(skin)
        end)
    end)

    ESX.RegisterServerCallback('jade_creator:hasSkin', function(source, callback)
        local xPlayer = ESX.GetPlayerFromId(source)
        if not xPlayer then callback(false) return end

        local cached = getSkinCache(source)
        if cached then callback(true) return end

        fetchSkin(source, xPlayer, function(skin)
            if skin then setSkinCache(source, skin) end
            callback(skin ~= nil)
        end)
    end)
end

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer)
    playerId = tonumber(playerId) or tonumber(source)
    if not playerId or playerId <= 0 then return end

    CreateThread(function()
        Wait(400)
        xPlayer = xPlayer or (getESX() and ESX.GetPlayerFromId(playerId))
        if not xPlayer then return end

        fetchSkin(playerId, xPlayer, function(skin)
            if skin then setSkinCache(playerId, skin) end
        end)
    end)
end)

local function fullStatusJson()
    local hunger = (Config.FirstNeeds and tonumber(Config.FirstNeeds.hunger)) or 1000000
    local thirst = (Config.FirstNeeds and tonumber(Config.FirstNeeds.thirst)) or 1000000
    local ok, encoded = pcall(json.encode, {
        { name = 'hunger', val = hunger, percent = 100 },
        { name = 'thirst', val = thirst, percent = 100 }
    })
    if ok and type(encoded) == 'string' then return encoded end
    return '[{"name":"hunger","val":1000000,"percent":100},{"name":"thirst","val":1000000,"percent":100}]'
end

persistFullNeeds = function(source)
    if Config.FirstNeeds and Config.FirstNeeds.enabled == false then return end

    local sharedObject = getESX()
    local xPlayer = sharedObject and sharedObject.GetPlayerFromId(source)
    if not xPlayer then return end

    fetchUserRows(source, xPlayer, function(_, matchedIdentifier, success)
        if not success or not matchedIdentifier then return end

        dbUpdate(
            [[
                UPDATE users SET status = @status
                WHERE identifier = @identifier
                AND (
                    status IS NULL
                    OR status = ''
                    OR status = 'null'
                    OR status = 'NULL'
                    OR status = '[]'
                    OR status = '{}'
                )
            ]],
            {
                ['@status'] = fullStatusJson(),
                ['@identifier'] = matchedIdentifier
            },
            function() end
        )
    end)
end

local starterBusy = {}
local starterDone = {}

local function inventoryCount(source, name)
    if GetResourceState('ox_inventory') ~= 'started' then return 0 end

    local ok, count = pcall(function()
        return exports.ox_inventory:GetItemCount(source, name)
    end)
    if ok and tonumber(count) then return tonumber(count) end

    ok, count = pcall(function()
        return exports.ox_inventory:Search(source, 'count', name)
    end)
    if ok and type(count) == 'number' then return count end
    if ok and type(count) == 'table' then
        local total = 0
        for _, amount in pairs(count) do
            total = total + (tonumber(amount) or 0)
        end
        return total
    end

    return 0
end

local function addStarterItem(source, name, count)
    local methods = {
        function()
            return exports.ox_inventory:AddItem(source, name, count)
        end,
        function()
            return exports['ox_inventory']:AddItem(source, name, count)
        end,
        function()
            return exports.ox_inventory:AddItem(tostring(source), name, count)
        end
    }

    if GetResourceState('ox_inventory') == 'started' then
        for i = 1, #methods do
            local ok, added = pcall(methods[i])
            if ok and added ~= false and added ~= nil then
                return true
            end
        end
    end

    local sharedObject = getESX()
    local xPlayer = sharedObject and sharedObject.GetPlayerFromId(source)
    if xPlayer and type(xPlayer.addInventoryItem) == 'function' then
        local ok = pcall(function()
            xPlayer.addInventoryItem(name, count)
        end)
        if ok then return true end
    end

    return false
end

local function kitComplete(source)
    local items = Config.FirstItems or {}
    for index = 1, #items do
        local item = items[index]
        local name = item and trim(item.name)
        local wanted = math.floor(tonumber(item and item.count) or 0)
        if name ~= '' and wanted > 0 and inventoryCount(source, name) < wanted then
            return false
        end
    end
    return true
end

giveStarterItems = function(source)
    source = tonumber(source)
    if not source or source <= 0 then return end
    if starterDone[source] or starterBusy[source] then return end

    local items = Config.FirstItems
    if type(items) ~= 'table' or #items == 0 then return end

    starterBusy[source] = true
    log(('Giving starter items to id %s'):format(source))

    CreateThread(function()
        for attempt = 1, 40 do
            if not GetPlayerName(source) then break end

            local allHave = true
            for index = 1, #items do
                local item = items[index]
                local name = item and trim(item.name)
                local wanted = math.floor(tonumber(item and item.count) or 0)
                if name ~= '' and wanted > 0 then
                    local have = inventoryCount(source, name)
                    if have < wanted then
                        addStarterItem(source, name, wanted - have)
                        Wait(50)
                        have = inventoryCount(source, name)
                        if have < wanted then
                            allHave = false
                        end
                    end
                end
            end

            if allHave or kitComplete(source) then
                starterDone[source] = true
                log(('Starter items given to id %s'):format(source))
                break
            end

            Wait(500)
        end

        starterBusy[source] = nil
        if not starterDone[source] then
            log(('Starter items FAILED for id %s'):format(source))
        end
    end)
end

RegisterNetEvent('vn_creator:fillFirstNeeds', function()
    local source = source
    if source <= 0 then return end
    persistFullNeeds(source)
    giveStarterItems(source)
end)

RegisterNetEvent('vn_creator:giveStarter', function()
    local source = source
    if source <= 0 then return end
    giveStarterItems(source)
end)

AddEventHandler('playerDropped', function()
    saveLocks[source] = nil
    starterBusy[source] = nil
    starterDone[source] = nil
end)

CreateThread(function()
    while getESX() == nil do Wait(100) end
    registerCallbacks()

    Wait(500)
    for _, player in ipairs(GetPlayers()) do
        local playerId = tonumber(player)
        local xPlayer = playerId and ESX.GetPlayerFromId(playerId)
        if xPlayer then
            fetchSkin(playerId, xPlayer, function(skin)
                if skin then setSkinCache(playerId, skin) end
            end)
        end
    end
end)

