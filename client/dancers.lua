local Config = require 'config.config'

PoleDance = PoleDance or {}
PoleDance.isStaff = false

local SCENE_RATE = 1.3
local LOOP_WAIT = 1000
local REACT_TICK = 100
local REACT_LOAD_TIMEOUT = 3000
local APPROACH_MAX = 2.0
local APPROACH_KEEP = 1.0
local APPROACH_MIN = 0.3
local APPROACH_LEVEL = 0.5
local APPROACH_TIME = 3000
local TOES = { 2108, 20781 }
local TOE_UP_MAN = 0.03       -- how far a toe bone is above the floor when the foot is on it
local TOE_UP_WOMAN = 0.05     -- shoes with a sole
local FEET_MAX = 0.35         -- more than this is a kick or a jump, not a wrong height
local FLOOR_WAIT = 10000      -- ms the room gets to load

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

---@param hidden boolean? not to be seen until the feet are on the floor
function PoleDance.createDancer(row, hidden)
    if not PoleDance.isModelValid(row.model) then return nil end

    local hash = joaat(row.model)
    if not pcall(lib.requestModel, hash) then return nil end
    local ped = CreatePed(4, hash, row.x, row.y, row.z, row.heading, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return nil end
    if hidden then SetEntityAlpha(ped, 0, false) end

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

-- The surface closest to where the feet were saved: the floor, a stage or something to stand on.
local function floorUnder(ped, row)
    local feet, best = row.z - 1.0, nil
    for _, what in ipairs({ 1, 17 }) do
        local ray = StartExpensiveSynchronousShapeTestLosProbe(row.x, row.y, feet + 1.2, row.x, row.y, feet - 1.5, what, ped, 7)
        local _, hit, at = GetShapeTestResult(ray)
        if (hit == true or hit == 1) and (not best or math.abs(at.z - feet) < math.abs(best - feet)) then best = at.z end
    end
    return best
end

-- Poles and lap dances set their own height; everybody else stands on their feet.
local function needsFeet(row)
    local style = Config.Styles[row.style]
    return not row.settled and style ~= nil and not style.pole and not style.ownHeight
end

local function show(handle)
    for alpha = 51, 204, 51 do
        if not DoesEntityExist(handle.ped) then return end
        SetEntityAlpha(handle.ped, alpha, false)
        Wait(60)
    end
    if DoesEntityExist(handle.ped) then ResetEntityAlpha(handle.ped) end
end

-- Puts a dancer on the floor, watches the lowest toe for half a second of the dance and puts the rest right.
local function settle(id, handle, row)
    local ped, saved = handle.ped, row.z
    local function live() return spawned[id] == handle and dancers[id] == row and DoesEntityExist(ped) end

    local untilT = GetGameTimer() + FLOOR_WAIT
    local floor = floorUnder(ped, row)
    while not floor and GetGameTimer() < untilT do
        Wait(250)
        if not live() then return end
        floor = floorUnder(ped, row)
    end
    if not floor then
        print(('dancer %s: no floor found, left at the saved height'):format(id))
        return show(handle)
    end

    row.z = floor + 1.0
    placePed(ped, row)
    Wait(800)   -- the dance blends in first
    local low
    for _ = 1, 10 do
        Wait(50)
        if not live() then return end
        ForcePedAiAndAnimationUpdate(ped, false, false)
        for _, bone in ipairs(TOES) do
            local z = GetPedBoneCoords(ped, bone, 0.0, 0.0, 0.0).z
            if not low or z < low then low = z end
        end
    end
    local off = low - floor - (IsPedMale(ped) and TOE_UP_MAN or TOE_UP_WOMAN)
    if math.abs(off) > FEET_MAX then off = 0.0 end
    row.z = row.z - off
    row.settled = true
    placePed(ped, row)
    print(('dancer %s: saved height was off by %.2f m, of that the feet %.2f m'):format(id, saved - row.z, off))
    show(handle)
end

local function spawn(id, row)
    local hidden = needsFeet(row)
    local handle = PoleDance.createDancer(row, hidden)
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
    if hidden then
        handle.reacting = true   -- no tip dance until she stands
        CreateThread(function()
            settle(id, handle, row)
            handle.reacting = nil
        end)
    end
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
    elseif not handle.reacting and not PoleDance.isPlaying(handle, row) then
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

local function isLive(id, handle)
    return spawned[id] == handle and DoesEntityExist(handle.ped)
end

local function waitWhileLive(id, handle, ms)
    local endAt = GetGameTimer() + ms
    while GetGameTimer() < endAt do
        if not isLive(id, handle) then return false end
        Wait(REACT_TICK)
    end
    return isLive(id, handle)
end

local function tipperPed(tipper)
    if type(tipper) ~= 'number' then return nil end
    local player = GetPlayerFromServerId(tipper)
    if player == -1 then return nil end
    local ped = GetPlayerPed(player)
    if ped == 0 or not DoesEntityExist(ped) then return nil end
    return ped
end

local function otherPoleStyle(reaction, row)
    local keys = type(reaction.poleStyles) == 'table' and reaction.poleStyles or {}
    local choices, count = {}, 0
    for i = 1, #keys do
        local style = Config.Styles[keys[i]]
        if style and style.pole and keys[i] ~= row.style then
            count = count + 1
            choices[count] = keys[i]
        end
    end
    return count > 0 and choices[math.random(count)] or nil
end

local function styleRow(row, key)
    return { id = row.id, style = key, x = row.x, y = row.y, z = row.z, heading = row.heading }
end

local function reactionClip(reaction, style)
    local alt = reaction.alt
    if type(alt) == 'table' and style.dict == reaction.dict and style.anim == reaction.clip then
        return alt.dict, alt.clip
    end
    return reaction.dict, reaction.clip
end

local function loadReactionDict(dict)
    if type(dict) ~= 'string' or not DoesAnimDictExist(dict) then return false end
    return pcall(lib.requestAnimDict, dict, REACT_LOAD_TIMEOUT) and HasAnimDictLoaded(dict)
end

-- Takes a pole dancer out of her scene and stands her where she is.
local function leavePole(handle, row)
    local ped = handle.ped
    stopScene(handle)
    ClearPedTasksImmediately(ped)
    local at = GetEntityCoords(ped)
    SetEntityCoordsNoOffset(ped, at.x, at.y, row.z, false, false, false)
    FreezeEntityPosition(ped, true)
end

local function facePed(ped, target)
    local at, to = GetEntityCoords(ped), GetEntityCoords(target)
    SetEntityHeading(ped, GetHeadingFromVector_2d(to.x - at.x, to.y - at.y))
end

local function stepToward(id, handle, row, target)
    local ped = handle.ped
    local to = GetEntityCoords(target)
    local gap = vec2(to.x - row.x, to.y - row.y)
    local distance = #gap
    local step = math.min(APPROACH_MAX, distance - APPROACH_KEEP)
    if step < APPROACH_MIN or math.abs(to.z - row.z) > APPROACH_LEVEL then return end

    local goal = vec2(row.x, row.y) + gap * (step / distance)
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, false)
    TaskGoStraightToCoord(ped, goal.x, goal.y, row.z, 1.0, APPROACH_TIME, GetHeadingFromVector_2d(gap.x, gap.y), 0.1)

    local endAt = GetGameTimer() + APPROACH_TIME
    while isLive(id, handle) and GetGameTimer() < endAt do
        local at = GetEntityCoords(ped)
        if #(vec2(at.x, at.y) - goal) <= 0.2 then break end
        Wait(REACT_TICK)
    end
    if not isLive(id, handle) then return end

    ClearPedTasksImmediately(ped)
    local at = GetEntityCoords(ped)
    if #(vec2(at.x - row.x, at.y - row.y)) > APPROACH_MAX + 0.5 or math.abs(at.z - row.z) > APPROACH_LEVEL then
        placePed(ped, row)
    end
    FreezeEntityPosition(ped, true)
end

local function playReactionClip(id, handle, row, reaction, style, tipper)
    local dict, clip = reactionClip(reaction, style)
    if type(clip) ~= 'string' or not loadReactionDict(dict) then return end

    local ped = handle.ped
    local target = tipperPed(tipper)
    if isLive(id, handle) and style.pole then
        leavePole(handle, row)
    elseif isLive(id, handle) and target and reaction.approach then
        stepToward(id, handle, row, target)
    end
    if isLive(id, handle) and target and reaction.face and DoesEntityExist(target) then
        facePed(ped, target)
    end
    if isLive(id, handle) then
        TaskPlayAnim(ped, dict, clip, 4.0, -4.0, -1, reaction.loop and 1 or 0, 0.0, false, false, false)
        waitWhileLive(id, handle, tonumber(reaction.duration) or 0)
    end
    RemoveAnimDict(dict)
end

local function runReaction(id, handle, row, reaction, tipper)
    local style = Config.Styles[row.style]
    if not style then return end

    local poleStyle = style.pole and otherPoleStyle(reaction, row)
    if poleStyle then
        PoleDance.playStyle(handle, styleRow(row, poleStyle))
        waitWhileLive(id, handle, tonumber(reaction.duration) or 0)
        return
    end
    playReactionClip(id, handle, row, reaction, style, tipper)
end

local function endReaction(id, handle, row)
    handle.reacting = nil
    if not isLive(id, handle) then return end
    placePed(handle.ped, row)
    PoleDance.playStyle(handle, row)
end

local function onDancerReact(id, key, tipper)
    if GetInvokingResource() then return end
    local handle, row = spawned[id], dancers[id]
    local reaction = type(key) == 'string' and Config.Reactions[key]
    if not handle or not row or type(reaction) ~= 'table' or handle.reacting then return end

    handle.reacting = true
    CreateThread(function()
        local ok, err = pcall(runReaction, id, handle, row, reaction, tipper)
        if not ok then
            print(('dancer %s could not play its reaction: %s'):format(id, err))
        end
        ok, err = pcall(endReaction, id, handle, row)
        if not ok then
            handle.reacting = nil
            print(('dancer %s could not return to its style: %s'):format(id, err))
        end
    end)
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
RegisterNetEvent('dps_poledance:dancerReact', onDancerReact)
AddEventHandler('onClientResourceStop', onResourceStop)

CreateThread(function()
    loadDancers()
    while true do
        refreshAll()
        Wait(LOOP_WAIT)
    end
end)
