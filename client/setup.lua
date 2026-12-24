local Config = require 'config.config'

PoleDance = PoleDance or {}

local STAND_HEIGHT = 1.0
local TURN_STEP = 5.0
local LIFT_STEP = 0.02
local SLIDE_STEP = 0.05
local AIM_RANGE = 15.0
local AIM_FLAGS = 17
local SNAP_RANGE = 0.15
local LEAVE_RANGE = 13.0
local CLICK_DELAY = 300
local POLE_MATCH_RANGE = 1.0
local MODEL_PATTERN = '^[%w_]+$'
local MODEL_MAX_LENGTH = 40
local PROP_TARGET = 'dps_poledance_place_prop'
local SCROLL_UP = { 241, 17 }
local SCROLL_DOWN = { 242, 16 }
local SHIFT = 21
local CTRL = 36
local SAVE = 24
local CANCEL = 25
local BLOCKED = { 14, 15, 16, 17, 24, 25, 36, 37, 140, 141, 142, 241, 242, 257, 263, 264 }
local HELP = 'Scroll: turn  \nShift + scroll: raise or lower  \nCtrl + scroll: slide forward or back  \n'
    .. 'Left click: save  \nRight click: cancel'

local session

local function notify(description, notifyType)
    lib.notify({ title = 'Dancer', description = description, type = notifyType })
end

local function findConfigPole(coords)
    for i = 1, #Config.Poles do
        local pole = Config.Poles[i]
        local p = pole.position
        if #(vec2(p.x, p.y) - vec2(coords.x, coords.y)) <= POLE_MATCH_RANGE and math.abs(p.z - coords.z) <= 3.0 then
            return pole
        end
    end
end

local function poleOfRow(row)
    if not row.pole_x then return nil end
    local coords = vec3(row.pole_x, row.pole_y, row.pole_z)
    return findConfigPole(coords) or { position = vec4(coords.x, coords.y, coords.z, 0.0) }
end

local function poleOfProp(entity)
    local coords = GetEntityCoords(entity)
    return { position = vec4(coords.x, coords.y, coords.z, GetEntityHeading(entity)) }
end

-- Where a dancer starts on a pole: the pole dance offset, or standing at the pole.
local function poleAnchor(pole, style)
    local p = pole.position
    if style.pole then
        local o = pole.dancer or PoleDance.DEFAULT_DANCER
        return vec3(p.x + o.x, p.y + o.y, p.z + o.z), o.w
    end
    return vec3(p.x, p.y, p.z + STAND_HEIGHT), p.w
end

local function copyRow(row, changes)
    local copy = {
        model = row.model, style = row.style,
        x = row.x, y = row.y, z = row.z, heading = row.heading,
        pole_x = row.pole_x, pole_y = row.pole_y, pole_z = row.pole_z,
    }
    for key, value in pairs(changes or {}) do
        copy[key] = value
    end
    return copy
end

local function sortedStyles(hasPole)
    local keys, count = {}, 0
    for key, style in pairs(Config.Styles) do
        if hasPole or not style.pole then
            count = count + 1
            keys[count] = key
        end
    end
    table.sort(keys, function(a, b)
        return (Config.Styles[a].order or 99) < (Config.Styles[b].order or 99)
    end)
    return keys
end

local function chooseModel(model, onPick)
    model = model:lower():gsub('%s+', '')
    if #model >= MODEL_MAX_LENGTH or not model:match(MODEL_PATTERN) or not PoleDance.isModelValid(model) then
        notify('That model does not exist', 'error')
        return
    end
    onPick(model)
end

local function askOtherModel(onPick)
    local input = lib.inputDialog('Dancer model', {
        { type = 'input', label = 'Model name', required = true, max = MODEL_MAX_LENGTH - 1 },
    })
    if input and input[1] then
        chooseModel(input[1], onPick)
    end
end

local function pickModel(onPick)
    local options = {}
    for i = 1, #Config.DancerModels do
        local entry = Config.DancerModels[i]
        options[i] = {
            title = entry.label,
            description = entry.model,
            icon = 'user',
            onSelect = function() chooseModel(entry.model, onPick) end,
        }
    end
    options[#options + 1] = {
        title = 'Other model name',
        icon = 'keyboard',
        onSelect = function() askOtherModel(onPick) end,
    }
    lib.registerContext({ id = 'dps_poledance_model', title = 'Pick a dancer', options = options })
    lib.showContext('dps_poledance_model')
end

local function pickStyle(hasPole, onPick)
    local keys = sortedStyles(hasPole)
    local options = {}
    for i = 1, #keys do
        local key = keys[i]
        options[i] = {
            title = Config.Styles[key].label,
            icon = 'shoe-prints',
            onSelect = function() onPick(key) end,
        }
    end
    lib.registerContext({ id = 'dps_poledance_style', title = 'Pick what they do', options = options })
    lib.showContext('dps_poledance_style')
end

local function poleDelta(s)
    local p = s.pole.position
    local delta = vec2(s.aim.x - p.x, s.aim.y - p.y)
    local length = #delta
    if length < SNAP_RANGE then return vec2(0.0, 0.0) end
    if length > Config.PoleRadius then
        delta = delta * (Config.PoleRadius / length)
    end
    return delta
end

local function basePoint(s)
    if not s.aim then return s.anchor end
    if s.pole then
        local delta = poleDelta(s)
        return vec3(s.anchor.x + delta.x, s.anchor.y + delta.y, s.anchor.z)
    end
    return vec3(s.aim.x, s.aim.y, s.aim.z + STAND_HEIGHT)
end

local function sessionRow(s)
    local base = basePoint(s)
    local rad = math.rad(s.heading)
    return copyRow(s.draft, {
        x = base.x - math.sin(rad) * s.slide,
        y = base.y + math.cos(rad) * s.slide,
        z = base.z + s.lift,
        heading = s.heading,
    })
end

local function blockControls()
    for i = 1, #BLOCKED do
        DisableControlAction(0, BLOCKED[i], true)
    end
end

-- Keeps the save or cancel click from reaching the game once the mode ends.
local function blockClickRelease()
    local releaseAt = GetGameTimer() + CLICK_DELAY
    CreateThread(function()
        while GetGameTimer() < releaseAt do
            blockControls()
            Wait(0)
        end
    end)
end

local function endSession(s)
    if session ~= s then return end
    session = nil
    lib.hideTextUI()
    if s.handle then
        PoleDance.deleteDancer(s.handle)
    end
    PoleDance.setHidden(nil)
    blockClickRelease()
end

local function isAnyJustPressed(controls)
    for i = 1, #controls do
        if IsDisabledControlJustPressed(0, controls[i]) then return true end
    end
    return false
end

local function isHeld(control)
    return IsControlPressed(0, control) or IsDisabledControlPressed(0, control)
end

local function readScroll()
    if isAnyJustPressed(SCROLL_UP) then return 1 end
    if isAnyJustPressed(SCROLL_DOWN) then return -1 end
    return 0
end

local function applyScroll(s, direction)
    if direction == 0 then return end
    if isHeld(SHIFT) then
        s.lift = s.lift + direction * LIFT_STEP
    elseif isHeld(CTRL) then
        s.slide = s.slide + direction * SLIDE_STEP
    else
        s.heading = (s.heading + direction * TURN_STEP) % 360.0
    end
end

local function mustLeave(row)
    if IsEntityDead(cache.ped) then return true end
    return #(GetEntityCoords(cache.ped) - vec3(row.x, row.y, row.z)) > LEAVE_RANGE
end

local function aimLoop(s)
    while session == s do
        local hit, _, coords = lib.raycast.fromCamera(AIM_FLAGS, 4, AIM_RANGE)
        if hit and hit ~= 0 then
            s.aim = coords
        end
    end
end

local function inputLoop(s)
    while session == s do
        blockControls()
        applyScroll(s, readScroll())
        local row = sessionRow(s)
        PoleDance.moveDancer(s.handle, row)

        if mustLeave(row) then
            endSession(s)
            notify('Placement cancelled', 'inform')
        elseif GetGameTimer() >= s.readyAt and IsDisabledControlJustPressed(0, SAVE) then
            endSession(s)
            s.onSave(row)
        elseif GetGameTimer() >= s.readyAt and IsDisabledControlJustPressed(0, CANCEL) then
            endSession(s)
            notify('Placement cancelled', 'inform')
        end
        Wait(0)
    end
end

local function firstAim()
    local hit, _, coords = lib.raycast.fromCamera(AIM_FLAGS, 4, AIM_RANGE)
    if hit and hit ~= 0 then return coords end
end

local function newSession(draft, pole, onSave)
    local style = Config.Styles[draft.style]
    local s = { draft = draft, pole = pole, onSave = onSave, lift = 0.0, slide = 0.0 }
    if pole then
        s.anchor, s.heading = poleAnchor(pole, style)
    else
        s.aim = firstAim()
        s.anchor = GetEntityCoords(cache.ped)
        s.heading = (GetEntityHeading(cache.ped) + 180.0) % 360.0
    end
    s.heading = draft.heading or s.heading
    s.readyAt = GetGameTimer() + CLICK_DELAY
    return s
end

local function showPreview(s)
    local handle = PoleDance.createDancer(sessionRow(s))
    if not handle then return false end
    SetEntityCollision(handle.ped, false, false)
    SetEntityAlpha(handle.ped, 200, false)
    s.handle = handle
    return true
end

local function startPlacement(draft, pole, onSave)
    if session then return end
    local s = newSession(draft, pole, onSave)
    if session then return end
    session = s
    if not showPreview(s) then
        session = nil
        PoleDance.setHidden(nil)
        notify('That model could not be loaded', 'error')
        return
    end
    lib.showTextUI(HELP)
    CreateThread(function() aimLoop(s) end)
    CreateThread(function() inputLoop(s) end)
end

local function getRow(id)
    local row = PoleDance.getDancer(id)
    if not row then
        notify('That dancer is gone', 'error')
    end
    return row
end

local function waitForRow(id)
    local deadline = GetGameTimer() + 2000
    while not PoleDance.getDancer(id) and GetGameTimer() < deadline do
        Wait(50)
    end
    return getRow(id)
end

local function changeDancer(id, changes)
    local row = getRow(id)
    if not row then return false end
    return lib.callback.await('dps_poledance:changeDancer', false, id, copyRow(row, changes)) == true
end

local function fineTune(id)
    local row = getRow(id)
    if not row then return end
    local input = lib.inputDialog('Fine tune', {
        { type = 'number', label = 'X offset (m)', default = 0, min = -5, max = 5, step = 0.01, precision = 2 },
        { type = 'number', label = 'Y offset (m)', default = 0, min = -5, max = 5, step = 0.01, precision = 2 },
        { type = 'number', label = 'Z offset (m)', default = 0, min = -5, max = 5, step = 0.01, precision = 2 },
        { type = 'number', label = 'Heading (0 to 360)', default = math.floor(row.heading * 10 + 0.5) / 10, min = 0, max = 360, step = 0.1, precision = 1 },
    })
    if not input then return end

    local changed = changeDancer(id, {
        x = row.x + (tonumber(input[1]) or 0),
        y = row.y + (tonumber(input[2]) or 0),
        z = row.z + (tonumber(input[3]) or 0),
        heading = tonumber(input[4]) or row.heading,
    })
    if changed then
        PoleDance.editDancer(id)
    end
end

local function moveDancer(id)
    local row = getRow(id)
    if not row or session then return end
    PoleDance.setHidden(id)
    startPlacement(copyRow(row), poleOfRow(row), function(placed)
        if changeDancer(id, placed) then
            PoleDance.editDancer(id)
        end
    end)
end

local function changeModel(id)
    pickModel(function(model)
        changeDancer(id, { model = model })
    end)
end

local function styleChanges(row, key)
    local changes = { style = key }
    local pole = poleOfRow(row)
    local style = Config.Styles[key]
    local wasPole = Config.Styles[row.style] and Config.Styles[row.style].pole or false
    if pole and (style.pole or false) ~= wasPole then
        local anchor, heading = poleAnchor(pole, style)
        changes.x, changes.y, changes.z, changes.heading = anchor.x, anchor.y, anchor.z, heading
    end
    return changes
end

local function changeStyle(id)
    local row = getRow(id)
    if not row then return end
    pickStyle(row.pole_x ~= nil, function(key)
        local current = getRow(id)
        if current then
            changeDancer(id, styleChanges(current, key))
        end
    end)
end

local function removeDancer(id)
    local answer = lib.alertDialog({
        header = 'Remove dancer',
        content = 'Remove this dancer for everyone?',
        centered = true,
        cancel = true,
    })
    if answer == 'confirm' then
        lib.callback.await('dps_poledance:removeDancer', false, id)
    end
end

function PoleDance.editDancer(id)
    if session or not waitForRow(id) then return end
    lib.registerContext({
        id = 'dps_poledance_edit',
        title = 'Edit dancer',
        options = {
            { title = 'Fine tune', description = 'Type exact offsets and heading', icon = 'sliders', onSelect = function() fineTune(id) end },
            { title = 'Move', description = 'Place the dancer again', icon = 'up-down-left-right', onSelect = function() moveDancer(id) end },
            { title = 'Change model', icon = 'user', onSelect = function() changeModel(id) end },
            { title = 'Change style', icon = 'shoe-prints', onSelect = function() changeStyle(id) end },
            { title = 'Remove', icon = 'trash', onSelect = function() removeDancer(id) end },
        },
    })
    lib.showContext('dps_poledance_edit')
end

local function saveNewDancer(row)
    local id = lib.callback.await('dps_poledance:addDancer', false, row)
    if id then
        PoleDance.editDancer(id)
    end
end

function PoleDance.startSetup(pole)
    if session then return end
    pickModel(function(model)
        pickStyle(pole ~= nil, function(style)
            local p = pole and pole.position
            local draft = {
                model = model, style = style,
                pole_x = p and p.x, pole_y = p and p.y, pole_z = p and p.z,
            }
            startPlacement(draft, pole, saveNewDancer)
        end)
    end)
end

function PoleDance.addPropTarget()
    exports.ox_target:removeModel(PoleDance.POLE_MODEL, PROP_TARGET)
    exports.ox_target:addModel(PoleDance.POLE_MODEL, {
        {
            name = PROP_TARGET,
            label = 'Place dancer here',
            icon = 'fas fa-user-plus',
            distance = 3.0,
            canInteract = function(entity)
                return PoleDance.isStaff and not findConfigPole(GetEntityCoords(entity))
            end,
            onSelect = function(data) PoleDance.startSetup(poleOfProp(data.entity)) end,
        },
    })
end

local function onSetup()
    if GetInvokingResource() then return end
    PoleDance.isStaff = true
    PoleDance.startSetup(nil)
end

local function onResourceStop(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    if session then
        endSession(session)
    end
    exports.ox_target:removeModel(PoleDance.POLE_MODEL, PROP_TARGET)
end

RegisterNetEvent('dps_poledance:setup', onSetup)
AddEventHandler('onClientResourceStop', onResourceStop)
