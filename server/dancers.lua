local Config = require 'config.config'

PoleDance = PoleDance or {}

local STAFF_ACE = 'command.dancersetup'
local WRITE_RANGE = 15.0
local MODEL_PATTERN = '^[%w_]+$'
local MODEL_MAX_LENGTH = 40
local TABLE_SQL = [[CREATE TABLE IF NOT EXISTS dps_poledance_dancers (
    id INT NOT NULL AUTO_INCREMENT,
    model VARCHAR(40) NOT NULL,
    style VARCHAR(40) NOT NULL,
    x DOUBLE NOT NULL,
    y DOUBLE NOT NULL,
    z DOUBLE NOT NULL,
    heading DOUBLE NOT NULL,
    pole_x DOUBLE NULL,
    pole_y DOUBLE NULL,
    pole_z DOUBLE NULL,
    created_by VARCHAR(64) NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id)
)]]

local dancers = {}
local dancerCount = 0
local loaded = false

local function notify(playerId, description, notifyType)
    TriggerClientEvent('ox_lib:notify', playerId, { title = 'Dancer', description = description, type = notifyType })
end

local function isStaff(playerId)
    return IsPlayerAceAllowed(playerId, STAFF_ACE) and true or false
end

local function isFinite(value)
    return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end

local function isNearPlayer(playerId, x, y, z)
    local ped = GetPlayerPed(playerId)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vec3(x, y, z)) <= WRITE_RANGE
end

local function isListedModel(model)
    for i = 1, #Config.DancerModels do
        if Config.DancerModels[i].model == model then return true end
    end
    return false
end

local function isModelAllowed(model)
    if type(model) ~= 'string' then return false end
    if isListedModel(model) then return true end
    return #model < MODEL_MAX_LENGTH and model:match(MODEL_PATTERN) ~= nil
end

local function readPole(data)
    if data.pole_x == nil and data.pole_y == nil and data.pole_z == nil then return true end
    if not (isFinite(data.pole_x) and isFinite(data.pole_y) and isFinite(data.pole_z)) then return false end
    return true, { x = data.pole_x, y = data.pole_y, z = data.pole_z }
end

-- Returns a clean row, or nil and the reason it was refused.
local function cleanDancer(playerId, data)
    if type(data) ~= 'table' then return nil, 'That dancer is not valid' end
    if not isModelAllowed(data.model) then return nil, 'That model is not allowed' end

    local style = type(data.style) == 'string' and Config.Styles[data.style]
    if not style then return nil, 'That style is not allowed' end

    if not (isFinite(data.x) and isFinite(data.y) and isFinite(data.z) and isFinite(data.heading)) then
        return nil, 'That position is not valid'
    end
    if not isNearPlayer(playerId, data.x, data.y, data.z) then
        return nil, 'Stand within 15 m of the dancer'
    end

    local poleOk, pole = readPole(data)
    if not poleOk then return nil, 'That pole is not valid' end
    if pole and not isNearPlayer(playerId, pole.x, pole.y, pole.z) then
        return nil, 'Stand within 15 m of the pole'
    end
    if style.pole and not pole then return nil, 'That style needs a pole' end

    return {
        model = data.model,
        style = data.style,
        x = data.x,
        y = data.y,
        z = data.z,
        heading = data.heading % 360.0,
        pole_x = pole and pole.x,
        pole_y = pole and pole.y,
        pole_z = pole and pole.z,
    }
end

local function getCreator(playerId)
    if GetResourceState('qbx_core') == 'started' then
        local player = exports.qbx_core:GetPlayer(playerId)
        local citizenid = player and player.PlayerData and player.PlayerData.citizenid
        if citizenid then return citizenid end
    end
    local license = GetPlayerIdentifierByType(playerId, 'license2') or GetPlayerIdentifierByType(playerId, 'license')
    return (license or ('id ' .. playerId)):sub(1, 64)
end

local function broadcast(id)
    TriggerClientEvent('dps_poledance:dancerChanged', -1, id, dancers[id])
end

local function refuse(playerId, reason)
    notify(playerId, reason, 'error')
    return false
end

local function insertDancer(row, creator)
    return MySQL.insert.await(
        'INSERT INTO dps_poledance_dancers (model, style, x, y, z, heading, pole_x, pole_y, pole_z, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { row.model, row.style, row.x, row.y, row.z, row.heading, row.pole_x, row.pole_y, row.pole_z, creator })
end

local function updateDancerRow(row)
    MySQL.update.await(
        'UPDATE dps_poledance_dancers SET model = ?, style = ?, x = ?, y = ?, z = ?, heading = ?, pole_x = ?, pole_y = ?, pole_z = ? WHERE id = ?',
        { row.model, row.style, row.x, row.y, row.z, row.heading, row.pole_x, row.pole_y, row.pole_z, row.id })
end

local function addDancer(playerId, data)
    if not loaded or not isStaff(playerId) then return refuse(playerId, 'You are not allowed to do that') end
    if dancerCount >= Config.MaxDancers then
        return refuse(playerId, ('The limit is %d dancers'):format(Config.MaxDancers))
    end
    local row, reason = cleanDancer(playerId, data)
    if not row then return refuse(playerId, reason) end

    dancerCount = dancerCount + 1
    local ok, id = pcall(insertDancer, row, getCreator(playerId))
    if not ok or not id then
        dancerCount = dancerCount - 1
        return refuse(playerId, 'The dancer could not be saved')
    end

    row.id = id
    dancers[id] = row
    broadcast(id)
    notify(playerId, 'Dancer saved', 'success')
    return id
end

local function changeDancer(playerId, id, data)
    if not loaded or not isStaff(playerId) then return refuse(playerId, 'You are not allowed to do that') end
    if type(id) ~= 'number' or not dancers[id] then return refuse(playerId, 'That dancer is gone') end
    local row, reason = cleanDancer(playerId, data)
    if not row then return refuse(playerId, reason) end

    row.id = id
    if not pcall(updateDancerRow, row) then return refuse(playerId, 'The dancer could not be saved') end
    if not dancers[id] then return false end
    dancers[id] = row
    broadcast(id)
    notify(playerId, 'Dancer saved', 'success')
    return true
end

local function removeDancer(playerId, id)
    if not loaded or not isStaff(playerId) then return refuse(playerId, 'You are not allowed to do that') end
    local row = type(id) == 'number' and dancers[id]
    if not row then return refuse(playerId, 'That dancer is gone') end
    if not isNearPlayer(playerId, row.x, row.y, row.z) then
        return refuse(playerId, 'Stand within 15 m of the dancer')
    end

    dancers[id] = nil
    dancerCount = dancerCount - 1
    if not pcall(MySQL.query.await, 'DELETE FROM dps_poledance_dancers WHERE id = ?', { id }) then
        dancers[id] = row
        dancerCount = dancerCount + 1
        return refuse(playerId, 'The dancer could not be removed')
    end
    PoleDance.clearReaction(id)
    broadcast(id)
    notify(playerId, 'Dancer removed', 'success')
    return true
end

local function listDancers()
    while not loaded do Wait(100) end
    local list, count = {}, 0
    for _, row in pairs(dancers) do
        count = count + 1
        list[count] = row
    end
    return list
end

local function loadDancers()
    MySQL.query.await(TABLE_SQL)
    local rows = MySQL.query.await(
        'SELECT id, model, style, x, y, z, heading, pole_x, pole_y, pole_z FROM dps_poledance_dancers') or {}
    for i = 1, #rows do
        local row = rows[i]
        dancers[row.id] = row
        dancerCount = dancerCount + 1
    end
    loaded = true
end

function PoleDance.getDancer(id)
    return type(id) == 'number' and dancers[id] or nil
end

lib.callback.register('dps_poledance:getDancers', listDancers)
lib.callback.register('dps_poledance:isStaff', isStaff)
lib.callback.register('dps_poledance:addDancer', addDancer)
lib.callback.register('dps_poledance:changeDancer', changeDancer)
lib.callback.register('dps_poledance:removeDancer', removeDancer)

lib.addCommand('dancersetup', {
    help = 'Place a dancer where you aim',
    restricted = 'group.admin',
}, function(source)
    TriggerClientEvent('dps_poledance:setup', source)
end)

MySQL.ready(loadDancers)
