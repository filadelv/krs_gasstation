-- server.lua
local cuboids = {}
local markers = {}

local xml = xmlLoadFile("data/gasstations.xml")
if not xml then
    outputDebugString("Nie można wczytać gasstations.xml")
    return
end

for _, gasNode in ipairs(xmlNodeGetChildren(xml)) do
    local colNode = xmlFindChild(gasNode, "colshape", 0)
    if colNode then
        local x = tonumber(xmlNodeGetAttribute(colNode, "x"))
        local y = tonumber(xmlNodeGetAttribute(colNode, "y"))
        local z = tonumber(xmlNodeGetAttribute(colNode, "z"))
        local sx = tonumber(xmlNodeGetAttribute(colNode, "sx"))
        local sy = tonumber(xmlNodeGetAttribute(colNode, "sy"))
        local sz = tonumber(xmlNodeGetAttribute(colNode, "sz"))

        createColCuboid(x, y, z, sx, sy, sz)
        table.insert(cuboids, {x = x, y = y, z = z, sx = sx, sy = sy, sz = sz})

        local distributorsNode = xmlFindChild(gasNode, "distributors", 0)
        if distributorsNode then
            for _, dNode in ipairs(xmlNodeGetChildren(distributorsNode)) do
                local id = xmlNodeGetAttribute(dNode, "id")

                local lineNode = xmlFindChild(dNode, "lineStart", 0)
                local lineX, lineY, lineZ = 0, 0, 0
                if lineNode then
                    lineX = tonumber(xmlNodeGetAttribute(lineNode, "x"))
                    lineY = tonumber(xmlNodeGetAttribute(lineNode, "y"))
                    lineZ = tonumber(xmlNodeGetAttribute(lineNode, "z"))
                end

                local markerNode = xmlFindChild(dNode, "marker", 0)
                if markerNode then
                    local markerX = tonumber(xmlNodeGetAttribute(markerNode, "x"))
                    local markerY = tonumber(xmlNodeGetAttribute(markerNode, "y"))
                    local markerZ = tonumber(xmlNodeGetAttribute(markerNode, "z"))

                    local marker = createMarker(markerX, markerY, markerZ, "cylinder", 1)
                    setElementData(marker, "id", id)

                    table.insert(markers, {
                        marker = marker,
                        id = id,
                        lineX = lineX,
                        lineY = lineY,
                        lineZ = lineZ
                    })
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

addEventHandler("onMarkerHit", root, function(hitElement)
    if getElementType(hitElement) ~= "player" then return end
    for _, m in ipairs(markers) do
        if m.marker == source then
            local fuelGunTaken = getElementData(hitElement, "fuelGunTaken") or false
            if not fuelGunTaken then
                setElementData(hitElement, "fuelGunTaken", true)
                triggerClientEvent(hitElement, "gasStation:takeFuelGun", hitElement, m.lineX, m.lineY, m.lineZ)
            else
                setElementData(hitElement, "fuelGunTaken", false)
                triggerClientEvent(hitElement, "gasStation:dropFuelGun", hitElement)
            end
            break
        end
    end
end)
