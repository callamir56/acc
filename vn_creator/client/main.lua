local ESX = nil

local creatorOpen = false
local firstTimeOpen = false
local spawnSelectorOpen = false
local rulesOpen = false
local currentSkin = nil
local lastAppliedSkin = nil
local isMale = true
local savePending = false
local playerLocked = false
local skinLoadedThisSpawn = false
local applyingSkin = false
local registeredFirstName = ''
local registeredLastName = ''
local protectUntil = 0
local protecting = false

local cam = nil
local camActive = false
local camMode = 'full'
local camHeading = 0.0
local camZoomOffset = 0.0
local camPitch = 0.0
local originalHeading = 0.0

local creatorSession = 0
local applyGeneration = 0
local loadGeneration = 0
local scheduleGeneration = 0

local CAM_MODES = {
    face = { zoom = 1.05, offset = 0.05, aimY = 0.30, fov = 40.0 },
    upper = { zoom = 1.55, offset = -0.20, aimY = 0.10, fov = 48.0 },
    full = { zoom = 2.30, offset = -0.55, aimY = -0.20, fov = 55.0 },
    lower = { zoom = 1.60, offset = 0.35, aimY = -1.10, fov = 46.0 }
}

local HEAD_BONE = 0x796E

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

local function shallowCopy(source)
    local copy = {}
    if type(source) ~= 'table' then return copy end
    for key, value in pairs(source) do copy[key] = value end
    return copy
end

local function isValidSkin(skin)
    return type(skin) == 'table' and next(skin) ~= nil
end

local function lockAtFirstSpawn()
    local spawn = Config.FirstSpawn
    if not spawn then
        print('[vn_creator] Config.FirstSpawn is missing.')
        return
    end

    local ped = PlayerPedId()
    playerLocked = true

    RequestCollisionAtCoord(spawn.x, spawn.y, spawn.z)
    local timeout = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < timeout do
        RequestCollisionAtCoord(spawn.x, spawn.y, spawn.z)
        Wait(50)
    end

    SetEntityCoordsNoOffset(ped, spawn.x, spawn.y, spawn.z, false, false, true)
    SetEntityHeading(ped, spawn.w or spawn.heading or 0.0)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetPlayerControl(PlayerId(), false, 0)
end

local function releaseFirstSpawn()
    if not playerLocked then return end

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetEntityInvincible(ped, false)
    SetPlayerControl(PlayerId(), true, 0)
    playerLocked = false
end

local function stopCamera()
    camActive = false

    if DoesCamExist(cam) then
        SetCamActive(cam, false)
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(cam, false)
    end

    cam = nil
end

local function updateCamera()
    if not camActive or not DoesCamExist(cam) then return end

    local ped = PlayerPedId()
    if not DoesEntityExist(ped) then return end

    local preset = CAM_MODES[camMode] or CAM_MODES.full
    SetCamFov(cam, preset.fov)
    SetEntityHeading(ped, 0.0)

    local head = GetPedBoneCoords(ped, HEAD_BONE, 0.0, 0.0, 0.0)
    if head.x == 0.0 and head.y == 0.0 and head.z == 0.0 then
        head = GetEntityCoords(ped)
    end

    local aimX = head.x
    local aimY = head.y
    local aimZ = head.z + preset.aimY
    local angle = math.rad(camHeading)
    local distance = math.max(0.45, math.min(6.0, preset.zoom + camZoomOffset))
    local pitch = math.rad(camPitch)
    local horizontalDistance = math.cos(pitch) * distance

    SetCamCoord(
        cam,
        aimX + math.sin(angle) * horizontalDistance,
        aimY + math.cos(angle) * horizontalDistance,
        aimZ + math.sin(pitch) * distance + preset.offset
    )
    PointCamAtCoord(cam, aimX, aimY, aimZ)
end

local function startCamera()
    stopCamera()

    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)

    camActive = true
    camHeading = 0.0
    camZoomOffset = 0.0
    camPitch = 0.0
    camMode = 'full'
    updateCamera()
end

local function applySkin(skin, callback)
    if not isValidSkin(skin) then
        if callback then callback(false) end
        return
    end

    applyGeneration = applyGeneration + 1
    local generation = applyGeneration
    local skinCopy = shallowCopy(skin)
    local completed = false

    currentSkin = skinCopy
    lastAppliedSkin = skinCopy
    isMale = tonumber(skinCopy.sex) ~= 1
    applyingSkin = true

    local function finish(success)
        if completed or generation ~= applyGeneration then return end
        completed = true
        applyingSkin = false
        skinLoadedThisSpawn = success == true
        if callback then callback(success == true) end
    end

    TriggerEvent('skinchanger:loadSkin', skinCopy, function()
        finish(true)
    end)

    SetTimeout(1500, function()
        finish(true)
    end)
end

local function loadDefaultModel(male, callback)
    applyGeneration = applyGeneration + 1
    applyingSkin = true
    isMale = male == true
    local completed = false

    local function finish()
        if completed then return end
        completed = true
        applyingSkin = false
        if callback then callback() end
    end

    TriggerEvent('skinchanger:loadDefaultModel', isMale, finish)
    SetTimeout(1000, finish)
end

local function buildMenu(expectedSession)
    if not creatorOpen or expectedSession ~= creatorSession then return end

    TriggerEvent('skinchanger:getData', function(components, maxValues)
        if not creatorOpen or expectedSession ~= creatorSession then return end

        local items = {}
        for index = 1, #(components or {}) do
            local component = components[index]
            items[#items + 1] = {
                name = component.name,
                label = component.label,
                value = component.value,
                textureof = component.textureof,
                max = (maxValues and maxValues[component.name]) or 10
            }
        end

        SendNUIMessage({
            action = 'setup',
            items = items,
            gender = isMale and 'male' or 'female',
            firstTime = firstTimeOpen
        })
    end)
end

local function randomizeSkin()
    if not creatorOpen or savePending then return end

    TriggerEvent('skinchanger:getData', function(_, maxValues)
        TriggerEvent('skinchanger:getSkin', function(skin)
            if not creatorOpen then return end

            local randomized = shallowCopy(skin)
            for name, maximum in pairs(maxValues or {}) do
                maximum = tonumber(maximum)
                if maximum and maximum > 0 and name ~= 'sex' then
                    randomized[name] = math.random(0, math.floor(maximum))
                end
            end

            randomized.sex = isMale and 0 or 1
            currentSkin = randomized
            applySkin(randomized)
            SendNUIMessage({ action = 'randomized', skin = randomized })
        end)
    end)
end

local function getCityById(id)
    if type(id) ~= 'string' or type(Config.Cities) ~= 'table' then return nil end
    for index = 1, #Config.Cities do
        local city = Config.Cities[index]
        if city and city.id == id then return city end
    end
    return nil
end

local function citiesForNui()
    local list = {}
    for index = 1, #(Config.Cities or {}) do
        local city = Config.Cities[index]
        list[#list + 1] = {
            id = city.id,
            name = city.name,
            tagline = city.tagline,
            image = city.image
        }
    end
    return list
end

local function isOnboarding()
    return firstTimeOpen or spawnSelectorOpen or rulesOpen or (creatorOpen and firstTimeOpen)
end

local function applyProtect(enable)
    local ped = PlayerPedId()
    if not DoesEntityExist(ped) then return end

    SetEntityInvincible(ped, enable)
    SetPlayerInvincible(PlayerId(), enable)
    SetEntityCanBeDamaged(ped, not enable)
    SetPedCanBeTargetted(ped, not enable)
    SetPedCanRagdoll(ped, not enable)
    SetEntityProofs(ped, enable, enable, enable, enable, enable, enable, enable, enable)

    if enable then
        local maxHealth = GetEntityMaxHealth(ped)
        if maxHealth < 200 then maxHealth = 200 end
        SetEntityHealth(ped, maxHealth)
        ClearPedBloodDamage(ped)
    end
end

local function startSpawnProtect()
    local seconds = tonumber(Config.FirstProtect) or 10
    if seconds < 0 then seconds = 0 end
    protectUntil = GetGameTimer() + math.floor(seconds * 1000)
end

local function applyFullNeeds()
    local cfg = Config.FirstNeeds or {}
    local hunger = tonumber(cfg.hunger) or 1000000
    local thirst = tonumber(cfg.thirst) or 1000000

    TriggerEvent('esx_status:set', 'hunger', hunger)
    TriggerEvent('esx_status:set', 'thirst', thirst)
    TriggerEvent('esx_status:add', 'hunger', hunger)
    TriggerEvent('esx_status:add', 'thirst', thirst)

    pcall(function()
        if GetResourceState('esx_status') == 'started' then
            exports.esx_status:set('hunger', hunger)
            exports.esx_status:set('thirst', thirst)
        end
    end)

    pcall(function()
        LocalPlayer.state:set('hunger', 100, true)
        LocalPlayer.state:set('thirst', 100, true)
    end)

    TriggerEvent('vn-hud:client:setNeeds', { hunger = 100, thirst = 100 })
    TriggerEvent('vn-hud:client:setStatus', { hunger = 100, thirst = 100 })
    TriggerEvent('hud:client:UpdateNeeds', 100, 100)
    TriggerEvent('esx_basicneeds:healPlayer')
end

local function fillFirstNeeds()
    if Config.FirstNeeds and Config.FirstNeeds.enabled == false then return end

    CreateThread(function()
        for _ = 1, 8 do
            applyFullNeeds()
            Wait(750)
        end
        TriggerServerEvent('vn_creator:fillFirstNeeds')
    end)
end

local function finishFirstSpawn()
    spawnSelectorOpen = false
    rulesOpen = false
    firstTimeOpen = false
    creatorOpen = false
    savePending = false
    creatorSession = creatorSession + 1

    stopCamera()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    SendNUIMessage({ action = 'closeSpawn' })
    SendNUIMessage({ action = 'closeRules' })
    releaseFirstSpawn()
    TriggerEvent('jade_creator:closed')
    startSpawnProtect()
    applyProtect(true)
    TriggerServerEvent('vn_creator:giveStarter')
    TriggerServerEvent('vn_creator:fillFirstNeeds')
    fillFirstNeeds()
    SetTimeout(1500, function()
        TriggerServerEvent('vn_creator:giveStarter')
    end)
    SetTimeout(4000, function()
        TriggerServerEvent('vn_creator:giveStarter')
    end)
end

local function trimName(value)
    if value == nil then return '' end
    return tostring(value):match('^%s*(.-)%s*$') or ''
end

local function rememberIdentityName(first, last)
    first = trimName(first)
    last = trimName(last)
    if first ~= '' then registeredFirstName = first end
    if last ~= '' then registeredLastName = last end
end

local function getPlayerDisplayName()
    if GetResourceState('vn_identity_custom') == 'started' then
        local ok, identity = pcall(function()
            return exports['vn_identity_custom']:GetIdentity()
        end)
        if ok and type(identity) == 'table' then
            rememberIdentityName(identity.firstname or identity.firstName, identity.lastname or identity.lastName)
        end
    end

    if ESX and type(ESX.GetPlayerData) == 'function' then
        local data = ESX.GetPlayerData()
        if type(data) == 'table' then
            rememberIdentityName(data.firstName or data.firstname, data.lastName or data.lastname)
        end
    end

    local full = trimName(('%s %s'):format(registeredFirstName, registeredLastName))
    if full ~= '' then return full end

    return GetPlayerName(PlayerId())
end

local function rulesForNui()
    local cfg = Config.Rules or {}
    local texts = {}
    for index = 1, 30 do
        local line = cfg.texts and cfg.texts[index]
        texts[index] = line ~= nil and tostring(line) or ''
    end

    return {
        brand = cfg.brand or 'VALERIAN',
        kicker = cfg.kicker or 'قرارداد شهروندی',
        title = cfg.title or 'قرارداد قوانین سرور',
        subtitle = cfg.subtitle or '',
        checkboxLabel = cfg.checkboxLabel or 'من قوانین را مطالعه کردم و می‌پذیرم',
        startLabel = cfg.startLabel or 'Start',
        serverSignTitle = cfg.serverSignTitle or 'امضا سرور',
        playerSignTitle = cfg.playerSignTitle or 'امضا بازیکن',
        serverSignature = cfg.serverSignature or 'Valerian',
        playerName = getPlayerDisplayName(),
        texts = texts
    }
end

local function openRules()
    local cfg = Config.Rules
    if type(cfg) ~= 'table' or cfg.enabled == false then
        finishFirstSpawn()
        return
    end

    rulesOpen = true
    spawnSelectorOpen = false
    creatorOpen = false
    savePending = false

    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'closeSpawn' })
    SendNUIMessage({
        action = 'openRules',
        rules = rulesForNui()
    })
end

local function teleportToCity(city)
    local coords = city and city.coords
    if not coords then
        finishFirstSpawn()
        return
    end

    local x = coords.x
    local y = coords.y
    local z = coords.z
    local heading = coords.w or coords.heading or 0.0

    DoScreenFadeOut(450)
    local fadeTimeout = GetGameTimer() + 2000
    while not IsScreenFadedOut() and GetGameTimer() < fadeTimeout do
        Wait(0)
    end

    local ped = PlayerPedId()
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, true)
    SetEntityHeading(ped, heading)

    local colTimeout = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < colTimeout do
        RequestCollisionAtCoord(x, y, z)
        Wait(50)
    end

    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetPlayerControl(PlayerId(), false, 0)
    playerLocked = true

    spawnSelectorOpen = false
    SendNUIMessage({ action = 'closeSpawn' })
    stopCamera()

    Wait(150)
    DoScreenFadeIn(800)
    openRules()
end

local function openSpawnSelector()
    if spawnSelectorOpen then return end

    local cities = citiesForNui()
    if #cities == 0 then
        finishFirstSpawn()
        return
    end

    spawnSelectorOpen = true
    creatorOpen = false
    savePending = false
    creatorSession = creatorSession + 1

    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'close' })
    SendNUIMessage({
        action = 'openSpawn',
        cities = cities
    })
end

local function closeCreator(fromSuccessfulSave)
    if spawnSelectorOpen or rulesOpen then return end
    if not creatorOpen then return end
    if savePending and not fromSuccessfulSave then return end
    if firstTimeOpen and not fromSuccessfulSave then return end

    creatorSession = creatorSession + 1
    creatorOpen = false
    savePending = false

    stopCamera()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })

    local ped = PlayerPedId()
    if firstTimeOpen and Config.FirstSpawn then
        SetEntityHeading(ped, Config.FirstSpawn.w or Config.FirstSpawn.heading or 0.0)
    else
        SetEntityHeading(ped, originalHeading)
    end

    firstTimeOpen = false
    releaseFirstSpawn()

    TriggerEvent('jade_creator:closed')
end

local function saveCharacter()
    if not creatorOpen or savePending then return end

    TriggerEvent('skinchanger:getSkin', function(skin)
        if not creatorOpen or savePending then return end

        if not isValidSkin(skin) then
            if ESX then ESX.ShowNotification('~r~Could not read character data.') end
            return
        end

        skin = shallowCopy(skin)
        skin.sex = isMale and 0 or 1
        currentSkin = skin
        lastAppliedSkin = skin
        savePending = true

        SendNUIMessage({ action = 'saving', value = true })
        TriggerServerEvent('jade_creator:save', skin, firstTimeOpen)
    end)
end

local function loadSavedSkin(force)
    if not ESX or creatorOpen or spawnSelectorOpen or rulesOpen then return end
    if skinLoadedThisSpawn and not force then return end

    loadGeneration = loadGeneration + 1
    local generation = loadGeneration

    ESX.TriggerServerCallback('jade_creator:getSkin', function(skin)
        if generation ~= loadGeneration or creatorOpen or spawnSelectorOpen or rulesOpen then return end

        if isValidSkin(skin) then
            applySkin(skin, function(success)
                if generation == loadGeneration and success then
                    skinLoadedThisSpawn = true
                end
            end)
        else
            skinLoadedThisSpawn = false
            TriggerEvent('jade_creator:noSkin')
        end
    end)
end

local function scheduleSkinLoad(delay, force)
    scheduleGeneration = scheduleGeneration + 1
    local generation = scheduleGeneration

    CreateThread(function()
        Wait(delay or 0)
        if generation ~= scheduleGeneration or creatorOpen or spawnSelectorOpen or rulesOpen then return end
        loadSavedSkin(force == true)
    end)
end

RegisterNetEvent('jade_creator:open', function(data)
    if creatorOpen or spawnSelectorOpen or rulesOpen then return end

    creatorSession = creatorSession + 1
    local session = creatorSession
    creatorOpen = true
    savePending = false
    firstTimeOpen = type(data) == 'table' and data.firstTime == true or false
    originalHeading = GetEntityHeading(PlayerPedId())

    if firstTimeOpen then lockAtFirstSpawn() end

    if type(data) == 'table' then
        rememberIdentityName(data.firstname or data.firstName, data.lastname or data.lastName)
        if data.sex ~= nil then
            local sex = tostring(data.sex):lower()
            isMale = not (sex == 'f' or sex == 'female' or tonumber(data.sex) == 1)
        end
    end

    startCamera()
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open',
        gender = isMale and 'male' or 'female',
        firstTime = firstTimeOpen
    })
    TriggerEvent('jade_creator:opened')

    local function openWithSkin(skin)
        if not creatorOpen or session ~= creatorSession then return end

        if isValidSkin(skin) then
            applySkin(skin, function()
                if creatorOpen and session == creatorSession then buildMenu(session) end
            end)
        else
            loadDefaultModel(isMale, function()
                if creatorOpen and session == creatorSession then buildMenu(session) end
            end)
        end
    end

    TriggerEvent('skinchanger:getSkin', function(liveSkin)
        if not creatorOpen or session ~= creatorSession then return end

        if isValidSkin(liveSkin) and not firstTimeOpen then
            openWithSkin(liveSkin)
        elseif isValidSkin(lastAppliedSkin) then
            openWithSkin(lastAppliedSkin)
        elseif ESX then
            ESX.TriggerServerCallback('jade_creator:getSkin', function(databaseSkin)
                openWithSkin(databaseSkin)
            end)
        else
            openWithSkin(nil)
        end
    end)
end)

RegisterNetEvent('jade_creator:applySkin', function(skin)
    if not isValidSkin(skin) then return end
    loadGeneration = loadGeneration + 1
    applySkin(skin)
end)

RegisterNetEvent('jade_creator:requestLoad', function()
    scheduleSkinLoad(0, true)
end)

RegisterNetEvent('jade_creator:saveResult', function(success, message, savedSkin)
    if success then
        savePending = false
        skinLoadedThisSpawn = true

        if isValidSkin(savedSkin) then
            currentSkin = shallowCopy(savedSkin)
            lastAppliedSkin = shallowCopy(savedSkin)
        end

        SendNUIMessage({ action = 'saving', value = false })
        if ESX then ESX.ShowNotification('~g~' .. (message or 'Character saved.')) end

        if firstTimeOpen then
            openSpawnSelector()
        else
            closeCreator(true)
        end
    else
        savePending = false
        SendNUIMessage({ action = 'saving', value = false })
        if ESX then ESX.ShowNotification('~r~' .. (message or 'Failed to save.')) end
    end
end)

RegisterNUICallback('jade_change', function(data, callback)
    if creatorOpen and not savePending and data and type(data.name) == 'string' then
        local value = tonumber(data.value)
        if value then
            TriggerEvent('skinchanger:change', data.name, value)
            currentSkin = currentSkin or {}
            currentSkin[data.name] = value
        end
    end
    callback('ok')
end)

RegisterNUICallback('jade_randomize', function(_, callback)
    randomizeSkin()
    callback('ok')
end)

RegisterNUICallback('jade_gender', function(data, callback)
    if not creatorOpen or savePending then callback('blocked') return end

    local male = data and data.gender == 'male'
    if male ~= isMale then
        isMale = male
        local session = creatorSession
        loadDefaultModel(isMale, function()
            if creatorOpen and session == creatorSession then
                buildMenu(session)
                SendNUIMessage({ action = 'gender', gender = isMale and 'male' or 'female' })
            end
        end)
    end

    callback('ok')
end)

RegisterNUICallback('jade_camera', function(data, callback)
    if data and CAM_MODES[data.mode] then
        camMode = data.mode
        updateCamera()
    end
    callback('ok')
end)

RegisterNUICallback('jade_camera_drag', function(data, callback)
    if not creatorOpen or savePending or not camActive or type(data) ~= 'table' then
        callback('blocked')
        return
    end

    local yaw = math.max(-80.0, math.min(80.0, tonumber(data.yaw) or 0.0))
    local pitch = math.max(-100.0, math.min(100.0, tonumber(data.pitch) or 0.0))
    camHeading = (camHeading - yaw * 0.18) % 360.0
    camPitch = math.max(-35.0, math.min(35.0, camPitch + pitch * 0.13))
    updateCamera()
    callback('ok')
end)

RegisterNUICallback('jade_camera_zoom', function(data, callback)
    if not creatorOpen or savePending or not camActive or type(data) ~= 'table' then
        callback('blocked')
        return
    end

    local delta = math.max(-240.0, math.min(240.0, tonumber(data.delta) or 0.0))
    camZoomOffset = math.max(-2.0, math.min(3.5, camZoomOffset + delta * 0.0045))
    updateCamera()
    callback('ok')
end)

RegisterNUICallback('jade_rotate', function(data, callback)
    if data and data.dir == 'left' then
        camHeading = (camHeading - 15.0) % 360.0
    elseif data and data.dir == 'right' then
        camHeading = (camHeading + 15.0) % 360.0
    end
    updateCamera()
    callback('ok')
end)

RegisterNUICallback('jade_save', function(_, callback)
    if savePending then callback('pending') return end
    saveCharacter()
    callback('ok')
end)

RegisterNUICallback('jade_cancel', function(_, callback)
    if firstTimeOpen or savePending or spawnSelectorOpen or rulesOpen then
        if ESX then ESX.ShowNotification('~y~Please save your character to continue.') end
        callback('blocked')
        return
    end

    closeCreator(false)
    callback('ok')
end)

RegisterNUICallback('jade_spawn', function(data, callback)
    if not spawnSelectorOpen or savePending then
        callback('blocked')
        return
    end

    local city = data and getCityById(data.id)
    if not city then
        callback('invalid')
        return
    end

    callback('ok')
    CreateThread(function()
        teleportToCity(city)
    end)
end)

RegisterNUICallback('jade_rules_accept', function(_, callback)
    if not rulesOpen then
        callback('blocked')
        return
    end

    callback('ok')
    finishFirstSpawn()
end)

RegisterNetEvent('esx:playerLoaded', function()
    skinLoadedThisSpawn = false
    currentSkin = nil
    lastAppliedSkin = nil
    registeredFirstName = ''
    registeredLastName = ''
    loadGeneration = loadGeneration + 1
    scheduleSkinLoad(2500, true)
end)

RegisterNetEvent('esx_identity_custom:identityUpdated', function(profile)
    if type(profile) ~= 'table' then return end
    rememberIdentityName(profile.firstName or profile.firstname, profile.lastName or profile.lastname)
end)

RegisterNetEvent('esx:onPlayerSpawn', function()
    scheduleSkinLoad(1500, not skinLoadedThisSpawn)
end)

AddEventHandler('playerSpawned', function()
    scheduleSkinLoad(1800, not skinLoadedThisSpawn)
end)

AddEventHandler('skinchanger:modelLoaded', function()
    if applyingSkin or creatorOpen or spawnSelectorOpen or rulesOpen or not isValidSkin(lastAppliedSkin) then return end

    scheduleGeneration = scheduleGeneration + 1
    local generation = scheduleGeneration
    CreateThread(function()
        Wait(450)
        if generation == scheduleGeneration and not creatorOpen and not spawnSelectorOpen and not rulesOpen and not applyingSkin then
            applySkin(lastAppliedSkin)
        end
    end)
end)

CreateThread(function()
    while getESX() == nil do Wait(100) end

    Wait(3500)
    if not creatorOpen and not spawnSelectorOpen and not rulesOpen and not skinLoadedThisSpawn then scheduleSkinLoad(0, true) end

    while true do
        Wait(30000)
        if not creatorOpen and not spawnSelectorOpen and not rulesOpen and ESX and not skinLoadedThisSpawn then
            scheduleSkinLoad(0, false)
        end
    end
end)

CreateThread(function()
    local lastNeeds = 0
    while true do
        local onboarding = isOnboarding()
        local guarded = onboarding or GetGameTimer() < protectUntil

        if onboarding then
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 322, true)
        end

        if guarded then
            applyProtect(true)
            protecting = true
            if GetGameTimer() - lastNeeds > 400 then
                applyFullNeeds()
                lastNeeds = GetGameTimer()
            end
            Wait(onboarding and 0 or 100)
        else
            if protecting then
                applyProtect(false)
                protecting = false
            end
            Wait(400)
        end
    end
end)

CreateThread(function()
    while true do
        if camActive and DoesCamExist(cam) then
            updateCamera()
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if GetCurrentResourceName() ~= resource then return end

    creatorSession = creatorSession + 1
    applyGeneration = applyGeneration + 1
    loadGeneration = loadGeneration + 1
    scheduleGeneration = scheduleGeneration + 1

    creatorOpen = false
    firstTimeOpen = false
    spawnSelectorOpen = false
    rulesOpen = false
    savePending = false
    applyingSkin = false

    stopCamera()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeSpawn' })
    SendNUIMessage({ action = 'closeRules' })
    releaseFirstSpawn()
end)

exports('LoadSavedSkin', function(force)
    loadSavedSkin(force == true)
end)
exports('ApplySkin', applySkin)
exports('IsCreatorOpen', function()
    return creatorOpen or spawnSelectorOpen or rulesOpen
end)
