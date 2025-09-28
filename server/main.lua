local cuboids = {}
local markers = {}

local xml = xmlLoadFile("data/gasstations.xml")
if not xml then
    outputDebugString("Nie można wczytać gasstations.xml")
    return
end

local function getNodeAttribute(node, attribute)
    local value = xmlNodeGetAttribute(node, attribute)
    if not value then
        outputDebugString("Missing attribute: " .. attribute)
    end
    return tonumber(value) or 0
end

local function createMarkerEntry(markerNode, lineX, lineY, lineZ)
    local id = xmlNodeGetAttribute(markerNode, "id")
    local markerX = getNodeAttribute(markerNode, "x")
    local markerY = getNodeAttribute(markerNode, "y")
    local markerZ = getNodeAttribute(markerNode, "z")
    
    local marker = createMarker(markerX, markerY, markerZ, "cylinder", 1)
    setElementData(marker, "id", id)
    
    return {
        marker = marker,
        id = id,
        lineX = lineX,
        lineY = lineY,
        lineZ = lineZ
    }
end

for _, gasNode in ipairs(xmlNodeGetChildren(xml)) do
    local colNode = xmlFindChild(gasNode, "colshape", 0)
    if colNode then
        local x = getNodeAttribute(colNode, "x")
        local y = getNodeAttribute(colNode, "y")
        local z = getNodeAttribute(colNode, "z")
        local sx = getNodeAttribute(colNode, "sx")
        local sy = getNodeAttribute(colNode, "sy")
        local sz = getNodeAttribute(colNode, "sz")

        createColCuboid(x, y, z, sx, sy, sz)
        table.insert(cuboids, {x = x, y = y, z = z, sx = sx, sy = sy, sz = sz})

        local distributorsNode = xmlFindChild(gasNode, "distributors", 0)
        if distributorsNode then
            for _, dNode in ipairs(xmlNodeGetChildren(distributorsNode)) do
                local lineNode = xmlFindChild(dNode, "lineStart", 0)
                local lineX, lineY, lineZ = 0, 0, 0
                if lineNode then
                    lineX = getNodeAttribute(lineNode, "x")
                    lineY = getNodeAttribute(lineNode, "y")
                    lineZ = getNodeAttribute(lineNode, "z")
                end

                local markerNode = xmlFindChild(dNode, "marker", 0)
                if markerNode then
                    local markerEntry = createMarkerEntry(markerNode, lineX, lineY, lineZ)
                    table.insert(markers, markerEntry)
                end
            end
        end
    end
end
xmlUnloadFile(xml)

local function sendCuboidsToPlayer(player)
    for _, c in ipairs(cuboids) do
        triggerClientEvent(player, "drawCuboidShape_add", resourceRoot, c.x, c.y, c.z, c.sx, c.sy, c.sz)
    end
end

addEventHandler("onPlayerJoin", root, function()
    setTimer(sendCuboidsToPlayer, 500, 1, source)
end)

setTimer(function()
    for _, ply in ipairs(getElementsByType("player")) do
        sendCuboidsToPlayer(ply)
    end
end, 500, 1)

addEvent("gasStation:refuelVehicle", true)
addEventHandler("gasStation:refuelVehicle", root, function(vehicle, amount)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return end
    local fuel = getElementData(vehicle, "fuel") or 0
    local maxFuel = getElementData(vehicle, "fuelCapacity") or 100
    fuel = math.min(fuel + amount, maxFuel)
    setElementData(vehicle, "fuel", fuel)
end)

local function toggleFuelGun(player)
    local fuelGunTaken = getElementData(player, "fuelGunTaken") or false
    setElementData(player, "fuelGunTaken", not fuelGunTaken)
    if not fuelGunTaken then
        triggerClientEvent(player, "gasStation:takeFuelGun", player, m.lineX, m.lineY, m.lineZ)
    else
        triggerClientEvent(player, "gasStation:dropFuelGun", player)
    end
end

addEventHandler("onMarkerHit", root, function(hitElement)
    if getElementType(hitElement) ~= "player" then return end
    for _, m in ipairs(markers) do
        if m.marker == source then
            toggleFuelGun(hitElement)
            break
        end
    end
end)

