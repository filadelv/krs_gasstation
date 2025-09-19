-- debug cuboids
local debugCuboids = {}
local distributors = {}
local debugMode = false -- /debuggs

addEvent("drawCuboidShape_add", true)
addEventHandler("drawCuboidShape_add", root, function(x, y, z, sx, sy, sz)
    table.insert(debugCuboids, {x = x, y = y, z = z, sx = sx, sy = sy, sz = sz})
end)

local fuelGunTaken = false
local hoseAttached = false
local attachedVehicle = nil
local targetX, targetY, targetZ = nil, nil, nil
local refuelTimer = nil

-- cuboid draw function
local function drawCuboid(c, col)
    local color = col or tocolor(255,0,0,150)
    local x,y,z,sx,sy,sz = c.x,c.y,c.z,c.sx,c.sy,c.sz
    local v = {
        {x, y, z}, {x+sx, y, z}, {x+sx, y+sy, z}, {x, y+sy, z},
        {x, y, z+sz}, {x+sx, y, z+sz}, {x+sx, y+sy, z+sz}, {x, y+sy, z+sz},
    }
    for _, line in ipairs({
        {1,2},{2,3},{3,4},{4,1}, -- dół
        {5,6},{6,7},{7,8},{8,5}, -- góra
        {1,5},{2,6},{3,7},{4,8}  -- pion
    }) do
        dxDrawLine3D(
            v[line[1]][1],v[line[1]][2],v[line[1]][3],
            v[line[2]][1],v[line[2]][2],v[line[2]][3],
            color
        )
    end
end

addCommandHandler("cuboids_clear", function() debugCuboids = {} outputChatBox("Cuboids cleared") end)
addCommandHandler("cuboids_list", function() outputChatBox("Cuboids: "..#debugCuboids) end)

-- fuel gun handler
addEvent("gasStation:takeFuelGun", true)
addEventHandler("gasStation:takeFuelGun", root, function(x, y, z)
    fuelGunTaken = true
    targetX, targetY, targetZ = x, y, z
end)

addEvent("gasStation:dropFuelGun", true)
addEventHandler("gasStation:dropFuelGun", root, function()
    fuelGunTaken = false
    hoseAttached = false
    attachedVehicle = nil
    if isElement(myGun) then 
        destroyElement(myGun) 
        myGun = nil
    end
    if isTimer(refuelTimer) then killTimer(refuelTimer) end
end)

addCommandHandler("stopfuel", function()
    fuelGunTaken = false
    hoseAttached = false
    attachedVehicle = nil
    targetX, targetY, targetZ = nil, nil, nil
    if isTimer(refuelTimer) then killTimer(refuelTimer) end
end)

local function getHosePoints(x1,y1,z1, x2,y2,z2, segments)
    local points = {}
    for i=0,segments do
        local t = i/segments
        local x = x1 + (x2-x1)*t
        local y = y1 + (y2-y1)*t
        local z = z1 + (z2-z1)*t - math.sin(t*math.pi)*0.8
        table.insert(points,{x,y,z})
    end
    return points
end

local function drawHose(endX, endY, endZ)
    local startX, startY, startZ = targetX, targetY, targetZ
    local points = getHosePoints(startX, startY, startZ, endX, endY, endZ, 30)
    for i=1,#points-1 do
        local p1=points[i]
        local p2=points[i+1]
        dxDrawLine3D(p1[1],p1[2],p1[3], p2[1],p2[2],p2[3], tocolor(0,0,0), 3)
    end
end

local function getClosestVehicle(maxDist)
    local px,py,pz = getElementPosition(localPlayer)
    local closest = nil
    local distClosest = maxDist or 3
    for _, veh in ipairs(getElementsByType("vehicle")) do
        local vx,vy,vz = getElementPosition(veh)
        local dist = getDistanceBetweenPoints3D(px,py,pz,vx,vy,vz)
        if dist < distClosest then
            closest = veh
            distClosest = dist
        end
    end
    return closest
end

-- default fuel offsets, may be override by xml
local fuelOffsets = {
    [411] = {x=1.05 , y=-2.1, z=0.1}, -- Infernus
    [602] = {x=1.05 , y=-2.1, z=0.1}, -- another
}
function getVehicleFuelPosition(vehicle)
    if not vehicle or not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" then return nil, nil, nil end
    local model = getElementModel(vehicle)
    local offset = fuelOffsets[model] or {x=0.0, y=-1.0, z=0.5}
    local x, y, z = getElementPosition(vehicle)
    local rX, rY, rZ = getElementRotation(vehicle)
    local radZ = math.rad(rZ)
    local tankX = x + offset.x*math.cos(radZ) - offset.y*math.sin(radZ)
    local tankY = y + offset.x*math.sin(radZ) + offset.y*math.cos(radZ)
    local tankZ = z + offset.z
    return tankX, tankY, tankZ
end

local fuelSideHitboxConfig = {
    width = 3, depth = 2, height = 1.0,
    color = tocolor(0,0,255,100),
}

function isPlayerAtFuelSide(vehicle)
    if not vehicle or not isElement(vehicle) then return false end
    local px, py, pz = getElementPosition(localPlayer)
    local tx, ty, tz = getVehicleFuelPosition(vehicle)
    if not tx then return false end
    local w, d, h = fuelSideHitboxConfig.width, fuelSideHitboxConfig.depth, fuelSideHitboxConfig.height
    local rZ = math.rad(getElementRotation(vehicle))
    local dx = px - tx
    local dy = py - ty
    local dz = pz - tz
    local localX = dx * math.cos(-rZ) - dy * math.sin(-rZ)
    local localY = dx * math.sin(-rZ) + dy * math.cos(-rZ)
    local localZ = dz
    if math.abs(localX) <= w/2 and math.abs(localY) <= d/2 and localZ >= 0 and localZ <= h then return true end
    return false
end

-- fuel indicator
local function drawFuel3D(vehicle)
    if not vehicle or not isElement(vehicle) then return end
    local fuel = getElementData(vehicle,"fuel") or 0
    local maxFuel = getElementData(vehicle,"fuelCapacity") or 100
    local perc = fuel/maxFuel
    local vx,vy,vz = getElementPosition(vehicle)
    local heightOffset = 1.5
    local sx,sy = getScreenFromWorldPosition(vx,vy,vz+heightOffset)
    if not sx or not sy then return end
    local barWidth, barHeight = 100, 10
    dxDrawRectangle(sx-barWidth/2, sy, barWidth, barHeight, tocolor(50,50,50,200))
    dxDrawRectangle(sx-barWidth/2, sy, barWidth*perc, barHeight, tocolor(0,255,0,200))
    dxDrawText(string.format("%d/%d L",fuel,maxFuel),
        sx-barWidth/2, sy-15, sx+barWidth/2, sy+barHeight,
        tocolor(255,255,255,255), 1, "default-bold", "center", "bottom")
end

local function toggleRefuel()
    if not fuelGunTaken then return end
    if hoseAttached then
        hoseAttached = false
        attachedVehicle = nil
        if isTimer(refuelTimer) then killTimer(refuelTimer) end
    else
        local veh = getClosestVehicle(4)
        if veh and isPlayerAtFuelSide(veh) then
            hoseAttached = true
            attachedVehicle = veh
            refuelTimer = setTimer(function()
                if attachedVehicle and isPlayerAtFuelSide(attachedVehicle) then
                    triggerServerEvent("gasStation:refuelVehicle", resourceRoot, attachedVehicle, 1)
                else
                    hoseAttached = false
                    attachedVehicle = nil
                    if isTimer(refuelTimer) then killTimer(refuelTimer) end
                end
            end, 1000, 0)
        else
            outputChatBox("Musisz stanąć po właściwej stronie baku!")
        end
    end
end

bindKey("e", "both", function(key,state)
    if state=="down" then
        toggleRefuel()
    elseif state=="up" then
        if hoseAttached then toggleRefuel() end
    end
end)

-- XML loader (loads colshapes + distributors from gasstations.xml)
addEventHandler("onClientResourceStart", resourceRoot, function()
    local xml = xmlLoadFile("data/gasstations.xml")
    if not xml then
        outputDebugString("[krs_gasstation] gasstations.xml not found or failed to load", 2)
    else
        for _, stationNode in ipairs(xmlNodeGetChildren(xml)) do
            local colNode = xmlFindChild(stationNode, "colshape", 0)
            if colNode then
                local x  = tonumber(xmlNodeGetAttribute(colNode, "x"))  or 0
                local y  = tonumber(xmlNodeGetAttribute(colNode, "y"))  or 0
                local z  = tonumber(xmlNodeGetAttribute(colNode, "z"))  or 0
                local sx = tonumber(xmlNodeGetAttribute(colNode, "sx")) or 1
                local sy = tonumber(xmlNodeGetAttribute(colNode, "sy")) or 1
                local sz = tonumber(xmlNodeGetAttribute(colNode, "sz")) or 1
                table.insert(debugCuboids, {x = x, y = y, z = z, sx = sx, sy = sy, sz = sz})
            end

            local distParent = xmlFindChild(stationNode, "distributors", 0)
            if distParent then
                for _, dNode in ipairs(xmlNodeGetChildren(distParent)) do
                    local id = xmlNodeGetAttribute(dNode, "id") or tostring(#distributors+1)
                    local lineStartNode = xmlFindChild(dNode, "lineStart", 0)
                    local markerNode = xmlFindChild(dNode, "marker", 0)
                    local lsx, lsy, lsz, mx, my, mz
                    if lineStartNode then
                        lsx = tonumber(xmlNodeGetAttribute(lineStartNode, "x")) or 0
                        lsy = tonumber(xmlNodeGetAttribute(lineStartNode, "y")) or 0
                        lsz = tonumber(xmlNodeGetAttribute(lineStartNode, "z")) or 0
                    end
                    if markerNode then
                        mx = tonumber(xmlNodeGetAttribute(markerNode, "x")) or 0
                        my = tonumber(xmlNodeGetAttribute(markerNode, "y")) or 0
                        mz = tonumber(xmlNodeGetAttribute(markerNode, "z")) or 0
                    end
                    table.insert(distributors, {
                        id = id,
                        lineStart = (lsx and lsy and lsz) and { x=lsx, y=lsy, z=lsz } or nil,
                        marker = (mx and my and mz) and { x=mx, y=my, z=mz } or nil,
                    })
                end
            end
        end

        xmlUnloadFile(xml)
        outputDebugString("[krs_gasstation] Loaded " .. tostring(#debugCuboids) .. " colshapes and " .. tostring(#distributors) .. " distributors", 0)
    end

    local oxml = xmlLoadFile("data/vehicle_fuel_offsets.xml")
    if oxml then
        local tmpOffsets = {}
        for _, vNode in ipairs(xmlNodeGetChildren(oxml)) do
            if xmlNodeGetName(vNode) == "vehicle" then
                local model = tonumber(xmlNodeGetAttribute(vNode, "model"))
                local offNode = xmlFindChild(vNode, "offset", 0)
                if model and offNode then
                    local ox = tonumber(xmlNodeGetAttribute(offNode, "x")) or 0
                    local oy = tonumber(xmlNodeGetAttribute(offNode, "y")) or 0
                    local oz = tonumber(xmlNodeGetAttribute(offNode, "z")) or 0
                    tmpOffsets[model] = { x = ox, y = oy, z = oz }
                end
            end
        end
        xmlUnloadFile(oxml)
        for k,v in pairs(tmpOffsets) do fuelOffsets[k] = v end
        outputDebugString("[krs_gasstation] Loaded vehicle_fuel_offsets.xml (" .. tostring(#( (function() local c=0; for _ in pairs(tmpOffsets) do c=c+1 end return {c} end)() ) ) .. " entries)", 0)
    else
        outputDebugString("[krs_gasstation] vehicle_fuel_offsets.xml not found; using defaults", 0)
    end
end)

addCommandHandler("debuggs", function()
    debugMode = not debugMode
    outputChatBox("Debug gasstations: " .. (debugMode and "ON" or "OFF"))
end)

-- ==========================
-- Main render
-- ==========================
local arrowTex = dxCreateTexture("assets/img/arrow_down.png")
local noteInStation = dxCreateTexture("assets/img/note_station.png")
local noteFuelGun = dxCreateTexture("assets/img/note_fuelgun.png")

local myGun = nil
local gunAttachedToVehicle = false

addEventHandler("onClientRender", root, function()
    local sx, sy = guiGetScreenSize() 
    local px, py, pz = getElementPosition(localPlayer)

    local inColShape = false
    for _, c in ipairs(debugCuboids) do
        local cx, cy, cz = c.x + c.sx/2, c.y + c.sy/2, c.z + c.sz/2
        local dist = getDistanceBetweenPoints3D(px, py, pz, cx, cy, cz)

        -- cuboid draw
        if debugMode and dist < 300 then 
            drawCuboid(c) 
        end

        -- check if player is in colshape
        if px >= c.x and px <= c.x + c.sx and 
           py >= c.y and py <= c.y + c.sy and 
           pz >= c.z and pz <= c.z + c.sz then
            inColShape = true
        end
    end

    if not fuelGunTaken then
        if isElement(myGun) then 
            destroyElement(myGun) 
            myGun = nil
        end
    end

    -- if player leave the colshape
    if fuelGunTaken and not inColShape then
        setElementData(localPlayer, "fuelGunTaken", false)
        hoseAttached = false
        attachedVehicle = nil
        if isTimer(refuelTimer) then 
            killTimer(refuelTimer) 
        end
        fuelGunTaken = false

        if isElement(myGun) then 
            destroyElement(myGun) 
            myGun = nil
        end

        return
    end

    -- arrow above tank
    for _, veh in ipairs(getElementsByType("vehicle")) do
        local tx, ty, tz = getVehicleFuelPosition(veh)
        if tx then
            local dist = getDistanceBetweenPoints3D(px, py, pz, tx, ty, tz)
            if dist < 10 and inColShape then
                local arrowZ = tz + 0.8 -- wysokość nad bakiem
                dxDrawMaterialLine3D(
                    tx, ty, arrowZ + 0.5,
                    tx, ty, arrowZ - 0.5,
                    arrowTex, 1, tocolor(255, 255, 0, 255), tx, ty
                )
            end
        end
    end

    if fuelGunTaken then
        if not isElement(myGun) then
            myGun = createObject(355, 0,0,0)
            exports["bone_attach"]:attachElementToBone(myGun, localPlayer, 12, -0.19, 0, 0, 140, 0, 90)
            gunAttachedToVehicle = false
        end

        if hoseAttached and attachedVehicle then
            local tx, ty, tz = getVehicleFuelPosition(attachedVehicle)
            if tx then
                drawFuel3D(attachedVehicle)

                -- odczepienie od gracza
                if not gunAttachedToVehicle then
                    exports["bone_attach"]:detachElementFromBone(myGun)
                    gunAttachedToVehicle = true
                end

                -- pozycjonowanie pistoletu
                local rX, rY, rZ = getElementRotation(attachedVehicle)
                local radZ = math.rad(rZ)
                local back = -0.2
                local verticalOffset = -0.1
                local smooth = 0.10

                local targetX = tx - back * math.cos(radZ)
                local targetY = ty - back * math.sin(radZ)
                local targetZ = tz + verticalOffset

                local curX, curY, curZ = getElementPosition(myGun)
                if not curX then
                    setElementPosition(myGun, targetX, targetY, targetZ)
                else
                    local nx = curX + (targetX - curX) * smooth
                    local ny = curY + (targetY - curY) * smooth
                    local nz = curZ + (targetZ - curZ) * smooth
                    setElementPosition(myGun, nx, ny, nz)
                end
                setElementRotation(myGun, 220, 180, rZ + 90)

                -- hose offset
                local hoseOffset = {forward = 0, right = -0.2, up = 0.0} 
                local gunX, gunY, gunZ = getElementPosition(myGun)
                local gRX, gRY, gRZ = getElementRotation(myGun)
                local rad = math.rad(gRZ)

                local dx = hoseOffset.forward * math.cos(rad) - hoseOffset.right * math.sin(rad)
                local dy = hoseOffset.forward * math.sin(rad) + hoseOffset.right * math.cos(rad)
                local dz = hoseOffset.up

                local hoseStartX = gunX + dx
                local hoseStartY = gunY + dy
                local hoseStartZ = gunZ + dz

                drawHose(hoseStartX, hoseStartY, hoseStartZ, tx, ty, tz)
            end
        else
            
            if gunAttachedToVehicle then
                exports["bone_attach"]:attachElementToBone(myGun, localPlayer, 12, -0.19, 0, 0, 140, 0, 90)
                gunAttachedToVehicle = false
            end

            local hx, hy, hz = getPedBonePosition(localPlayer, 25)
            drawHose(hx, hy, hz)
        end
    end

    -- ==========================
    if debugMode then
        local dbgVeh = getClosestVehicle(5)
        if dbgVeh then
            local tx, ty, tz = getVehicleFuelPosition(dbgVeh)
            if tx then
                local w, d, h = fuelSideHitboxConfig.width, fuelSideHitboxConfig.depth, fuelSideHitboxConfig.height
                local box = {
                    x = tx - w/2,
                    y = ty - d/2,
                    z = tz,
                    sx = w,
                    sy = d,
                    sz = h
                }
                drawCuboid(box, fuelSideHitboxConfig.color)
            end
        end
    end

    local imgW, imgH = 1100/2, 245/2
    local posX = (sx - imgW) / 2
    local posY = 50

    if inColShape and not fuelGunTaken then
        dxDrawImage(posX, posY, imgW, imgH, noteInStation, 0, 0, 0, tocolor(255,255,255,255))
    end

    if fuelGunTaken then
        dxDrawImage(posX, posY, imgW, imgH, noteFuelGun, 0, 0, 0, tocolor(255,255,255,255))
    end
end)


function replaceWeaponModel()
    local txd = engineLoadTXD("assets/models/Model.txd")
    engineImportTXD(txd, 355)
    local dff = engineLoadDFF("assets/models/Model.dff")
    engineReplaceModel(dff, 355)
end
addEventHandler("onClientResourceStart", resourceRoot, replaceWeaponModel)
