local Config = require 'config.config'

PoleDance = PoleDance or {}
PoleDance.isStaff = false

local SCENE_RATE = 1.3
local LOOP_WAIT = 1000

local dancers = {}
local spawned = {}
local hiddenId

local function startScene(handle, row, style)
    local scene = CreateSynchronizedScene(row.x, row.y, row.z, 0.0, 0.0, row.heading, 2)
    SetSynchronizedSceneLooped(scene, true)
    SetSynchronizedSceneRate(scene, SCENE_RATE)
    TaskSynchronizedScene(handle.ped, scene, style.dict, style.anim, 1.5, -4.0, 1, 1, 1000.0, 0)
    handle.scene = scene
end

local function stopScene(handle)
    if not handle.scene then return end
    if DisposeSynchronizedScene then
        DisposeSynchronizedScene(handle.scene)
    end
    handle.scene = nil
end

local function placePed(ped, row)
    SetEntityCoordsNoOffset(ped, row.x, row.y, row.z, false, false, false)
    SetEntityHeading(ped, row.heading)
end

function PoleDance.playStyle(handle, row)
    local style = Config.Styles[row.style]
    if not style then return end

    lib.requestAnimDict(style.dict)
    if not DoesEntityExist(handle.ped) then return end
    stopScene(handle)
    if style.pole then
        FreezeEntityPosition(handle.ped, false)
        startScene(handle, row, style)
    else
        placePed(handle.ped, row)
        FreezeEntityPosition(handle.ped, true)
        TaskPlayAnim(handle.ped, style.dict, style.anim, 8.0, -8.0, -1, style.flag or 1, 0.0, false, false, false)
    end
    RemoveAnimDict(style.dict)
end

function PoleDance.isPlaying(handle, row)
    local style = Config.Styles[row.style]
    if not style then return true end
    if style.pole then
        return handle.scene ~= nil and IsSynchronizedSceneRunning(handle.scene)
    end
    return IsEntityPlayingAnim(handle.ped, style.dict, style.anim, 3)
end

function PoleDance.moveDancer(handle, row)
    if handle.scene then
        SetSynchronizedSceneOrigin(handle.scene, row.x, row.y, row.z, 0.0, 0.0, row.heading, true)
    else
        placePed(handle.ped, row)
    end
end

function PoleDance.isModelValid(model)
    local hash = joaat(model)
    return IsModelInCdimage(hash) and IsModelAPed(hash)
end

function PoleDance.createDancer(row)
    if not PoleDance.isModelValid(row.model) then return nil end

    local hash = joaat(row.model)
    if not pcall(lib.requestModel, hash) then return nil end
    local ped = CreatePed(4, hash, row.x, row.y, row.z, row.heading, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return nil end

    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedDiesWhenInjured(ped, false)
    placePed(ped, row)

    local handle = { ped = ped }
    local ok, err = pcall(PoleDance.playStyle, handle, row)
    if not ok then
        print(('dancer %s could not start its style: %s'):format(row.id or 'preview', err))
        PoleDance.deleteDancer(handle)
        return nil
    end
    return handle
end

function PoleDance.deleteDancer(handle)
    stopScene(handle)
    if DoesEntityExist(handle.ped) then
        DeleteEntity(handle.ped)
    end
end

function PoleDance.getDancer(id)
    return dancers[id]
end

local function addTargets(id, ped)
    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'dps_poledance_tip_placed',
            label = 'Tip dancer',
            icon = 'fas fa-dollar-sign',
            distance = Config.Tips.distance,
            onSelect = function() PoleDance.askTip({ placed = id }) end,
        },
        {
            name = 'dps_poledance_edit',
            label = 'Edit dancer',
            icon = 'fas fa-pen',
            distance = 3.0,
            canInteract = function() return PoleDance.isStaff end,
            onSelect = function() PoleDance.editDancer(id) end,
        },
    })
end

local function despawn(id)
    local handle = spawned[id]
    if not handle then return end
    spawned[id] = nil
    if DoesEntityExist(handle.ped) then
        exports.ox_target:removeLocalEntity(handle.ped)
    end
    PoleDance.deleteDancer(handle)
end

local function spawn(id, row)
    local handle = PoleDance.createDancer(row)
    if not handle then
        row.failed = true
        return
    end
    if dancers[id] ~= row or hiddenId == id then
        PoleDance.deleteDancer(handle)
        return
    end
    spawned[id] = handle
    addTargets(id, handle.ped)
end

local function isWanted(id, row, coords)
    if row.failed or hiddenId == id then return false end
    return #(coords - vec3(row.x, row.y, row.z)) <= Config.DancerDistance
end

local function refreshDancer(id, row, coords)
    local handle = spawned[id]
    local wanted = isWanted(id, row, coords)
    if handle and (not wanted or not DoesEntityExist(handle.ped)) then
        despawn(id)
        handle = nil
    end
    if not wanted then return end

    if not handle then
        spawn(id, row)
    elseif not PoleDance.isPlaying(handle, row) then
        PoleDance.playStyle(handle, row)
    end
end

local function refreshAll()
    local coords = GetEntityCoords(cache.ped)
    local ids, count = {}, 0
    for id in pairs(dancers) do
        count = count + 1
        ids[count] = id
    end
    for i = 1, count do
        local row = dancers[ids[i]]
        if row then
            refreshDancer(ids[i], row, coords)
        end
    end
end

function PoleDance.setHidden(id)
    hiddenId = id
    if id then
        despawn(id)
    end
end

local function onDancerChanged(id, row)
    if GetInvokingResource() then return end
    despawn(id)
    dancers[id] = row
end

local function loadDancers()
    PoleDance.isStaff = lib.callback.await('dps_poledance:isStaff', false) == true
    local list = lib.callback.await('dps_poledance:getDancers', false) or {}
    for i = 1, #list do
        dancers[list[i].id] = dancers[list[i].id] or list[i]
    end
end

local function despawnAll()
    for id in pairs(spawned) do
        despawn(id)
    end
end

local function onResourceStop(resourceName)
    if GetCurrentResourceName() == resourceName then
        despawnAll()
    end
end

RegisterNetEvent('dps_poledance:dancerChanged', onDancerChanged)
AddEventHandler('onClientResourceStop', onResourceStop)

CreateThread(function()
    loadDancers()
    while true do
        refreshAll()
        Wait(LOOP_WAIT)
    end
end)
