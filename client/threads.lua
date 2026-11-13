-- Zyra Dealerships - Complete Client Thread Script
-- This script manages all dealership functionality including zones, cameras, NPCs, purchases, and test drives

-- ============================================================================
-- GLOBAL VARIABLES AND STATE
-- ============================================================================

-- Global dealership data from server
dealershipsData = {}

-- Global vehicle color customization storage
vehicleColors = {}

-- Last server update timestamp
local lastUpdateTime = 0

-- Active preview vehicle entity
local previewVehicle = nil

-- Preview vehicle spawn flag
local isPreviewVehicleSpawned = false

-- Active camera entity
local activeCamera = nil

-- Entity storage for zone management
local entityStorage = {
    npcs = {},
    markers = {},
    exhibitors = {},
    zones = {}
}

-- Cleanup tracking for all spawned peds
local createdPeds = {}

-- Camera system configuration and state
local cameraConfig = {
    zoom = 1.0,
    rotation = 0.0,
    baseDistance = 5.0,
    height = 1.0,
    targetZoom = 1.0,
    targetRotation = 0.0,
    targetHeight = 1.0,
    smoothSpeed = 0.1,
    isAnimating = false,
    savedZoom = 1.0,
    savedRotation = 0.0,
    savedHeight = 1.0,
    minZoom = 0.3,
    maxZoom = 3.0,
    minHeight = 0.5,
    maxHeight = 4.0,
    minDistance = 2.0,
    maxDistance = 15.0
}

-- UI rendering state
local uiState = {
    marker = false,
    npc = false
}

-- Active test drive vehicle
local testDriveVehicle = false

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

-- Linear interpolation for smooth transitions
function lerp(startValue, endValue, alpha)
    local delta = endValue - startValue
    local interpolated = delta * alpha
    local result = startValue + interpolated
    return result
end

-- Count table elements (including non-numeric keys)
function table.count(tbl)
    local count = 0
    for _ in pairs(tbl) do
        count = count + 1
    end
    return count
end

-- ============================================================================
-- ENTITY CLEANUP FUNCTIONS
-- ============================================================================

-- Clean up all dealership entities
local function cleanupAllEntities()
    -- Delete NPCs
    for _, npcData in pairs(entityStorage.npcs) do
        if DoesEntityExist(npcData.ped) then
            DeleteEntity(npcData.ped)
        end
    end
    entityStorage.npcs = {}
    
    -- Delete exhibitor vehicles
    for _, exhibitorData in pairs(entityStorage.exhibitors) do
        if DoesEntityExist(exhibitorData.vehicle) then
            DeleteEntity(exhibitorData.vehicle)
        end
    end
    entityStorage.exhibitors = {}
    
    -- Clear markers
    entityStorage.markers = {}
    
    -- Preserve blips, reset zones
    local preservedBlips = {}
    for zoneId, zoneData in pairs(entityStorage.zones) do
        if zoneData.blip then
            if DoesBlipExist(zoneData.blip) then
                preservedBlips[zoneId] = {
                    blip = zoneData.blip,
                    coords = zoneData.coords
                }
            end
        end
    end
    
    entityStorage.zones = {}
    
    for zoneId, blipData in pairs(preservedBlips) do
        entityStorage.zones[zoneId] = {
            blip = blipData.blip,
            coords = blipData.coords,
            loaded = false
        }
    end
end

-- ============================================================================
-- COORDINATE PARSING
-- ============================================================================

-- Parse various coordinate formats into vector4
local function parseCoordinates(coordData)
    if not coordData then
        return nil
    end
    
    if type(coordData) ~= "table" then
        return nil
    end
    
    -- Handle coords sub-table
    if coordData.coords then
        if type(coordData.coords) == "table" then
            local coords = coordData.coords
            if coords.x and coords.y and coords.z then
                return {
                    x = coords.x,
                    y = coords.y,
                    z = coords.z,
                    w = coords.heading or 0.0
                }
            end
        end
    end
    
    -- Handle direct x, y, z
    if coordData.x and coordData.y and coordData.z then
        return {
            x = coordData.x,
            y = coordData.y,
            z = coordData.z,
            w = coordData.heading or 0.0
        }
    end
    
    -- Handle indexed array [x, y, z, heading]
    if type(coordData) == "table" then
        if coordData[1] and coordData[2] and coordData[3] then
            return {
                x = coordData[1],
                y = coordData[2],
                z = coordData[3],
                w = coordData[4] or 0.0
            }
        end
    end
    
    return nil
end

-- ============================================================================
-- VEHICLE SELECTION
-- ============================================================================

-- Get random vehicle model from stock
local function getRandomVehicleModel(stockData, excludeModels)
    local inStockModels = {}
    local allModels = {}
    
    for _, categoryData in pairs(stockData) do
        if type(categoryData) == "table" then
            if categoryData.categoryStock then
                for _, vehicleData in pairs(categoryData.categoryStock) do
                    if type(vehicleData) == "table" then
                        if vehicleData.model then
                            local vehicleModel = vehicleData.model
                            
                            -- Check exclusion list
                            if excludeModels and #excludeModels > 0 then
                                local shouldExclude = false
                                for _, excludedModel in ipairs(excludeModels) do
                                    if excludedModel == vehicleModel then
                                        shouldExclude = true
                                        break
                                    end
                                end
                                
                                if shouldExclude then
                                    goto continue
                                end
                            end
                            
                            table.insert(allModels, vehicleModel)
                            
                            if vehicleData.stock and vehicleData.stock > 0 then
                                table.insert(inStockModels, vehicleModel)
                            end
                            
                            ::continue::
                        end
                    end
                end
            end
        end
    end
    
    local modelList = (#inStockModels > 0 and inStockModels) or allModels
    
    if #modelList > 0 then
        local randomIndex = math.random(1, #modelList)
        return modelList[randomIndex]
    end
    
    return nil
end

-- ============================================================================
-- NPC SPAWNING
-- ============================================================================

-- Spawn NPC at dealership
local function spawnNPC(npcConfig, dealershipId)
    local spawnCoords = parseCoordinates(npcConfig)
    if not spawnCoords then
        return nil
    end
    
    local npcModel = npcConfig.model or npcConfig.hash or "a_m_y_business_01"
    local modelHash = GetHashKey(npcModel)
    
    RequestModel(modelHash)
    local timeout = 0
    while not HasModelLoaded(modelHash) and timeout < 50 do
        Wait(100)
        timeout = timeout + 1
    end
    
    if not HasModelLoaded(modelHash) then
        return nil
    end
    
    local heading = spawnCoords.w + 1.0
    if not heading then
        heading = 0.0
    end
    
    local npcPed = CreatePed(4, modelHash, spawnCoords.x, spawnCoords.y, spawnCoords.z, heading, false, true)
    
    table.insert(createdPeds, npcPed)
    
    if not DoesEntityExist(npcPed) then
        SetModelAsNoLongerNeeded(modelHash)
        return nil
    end
    
    SetEntityAsMissionEntity(npcPed, true, true)
    SetPedRandomComponentVariation(npcPed, false)
    SetEntityInvincible(npcPed, true)
    FreezeEntityPosition(npcPed, true)
    SetBlockingOfNonTemporaryEvents(npcPed, true)
    
    local npcId = string.format("%s_npc_%s", dealershipId, math.floor(spawnCoords.x) .. math.floor(spawnCoords.y))
    
    entityStorage.npcs[npcId] = {
        ped = npcPed,
        coords = spawnCoords,
        dealership = dealershipId,
        data = npcConfig
    }
    
    SetModelAsNoLongerNeeded(modelHash)
    
    return npcId
end

-- ============================================================================
-- VEHICLE SPAWNING
-- ============================================================================

-- Spawn exhibitor vehicle
local function spawnExhibitorVehicle(exhibitorConfig, dealershipId, vehicleModel)
    if not vehicleModel then
        return nil
    end
    
    local spawnCoords = parseCoordinates(exhibitorConfig)
    if not spawnCoords then
        return nil
    end
    
    local modelHash = GetHashKey(vehicleModel)
    
    RequestModel(modelHash)
    local timeout = 0
    while not HasModelLoaded(modelHash) and timeout < 50 do
        Wait(100)
        timeout = timeout + 1
    end
    
    if not HasModelLoaded(modelHash) then
        return nil
    end
    
    local heading = spawnCoords.w + 1.0
    if not heading then
        heading = 0.0
    end
    
    local exhibitorVehicle = CreateVehicle(modelHash, spawnCoords.x, spawnCoords.y, spawnCoords.z, heading, false, false)
    
    if not DoesEntityExist(exhibitorVehicle) then
        SetModelAsNoLongerNeeded(modelHash)
        return nil
    end
    
    SetEntityAsMissionEntity(exhibitorVehicle, true, true)
    SetVehicleOnGroundProperly(exhibitorVehicle)
    SetEntityInvincible(exhibitorVehicle, true)
    FreezeEntityPosition(exhibitorVehicle, true)
    SetVehicleDoorsLocked(exhibitorVehicle, 2)
    SetVehicleUndriveable(exhibitorVehicle, true)
    SetVehicleDirtLevel(exhibitorVehicle, 0.0)
    SetVehicleModKit(exhibitorVehicle, 0)
    SetVehicleWindowTint(exhibitorVehicle, 1)
    
    local exhibitorId = string.format("%s_exhibitor_%s", dealershipId, math.floor(spawnCoords.x) .. math.floor(spawnCoords.y))
    
    entityStorage.exhibitors[exhibitorId] = {
        vehicle = exhibitorVehicle,
        coords = spawnCoords,
        dealership = dealershipId,
        model = vehicleModel,
        data = exhibitorConfig
    }
    
    SetModelAsNoLongerNeeded(modelHash)
    
    return exhibitorId
end

-- ============================================================================
-- ZONE CENTER DETECTION
-- ============================================================================

-- Get zone center coordinates
local function getZoneCenterCoords(dealershipData)
    -- Try center marker
    if dealershipData.center then
        if type(dealershipData.center) == "table" then
            local coords = parseCoordinates(dealershipData.center)
            if coords then
                return coords
            end
        end
    end
    
    -- Try first NPC
    if dealershipData.npcs then
        if next(dealershipData.npcs) then
            for _, npcData in pairs(dealershipData.npcs) do
                local coords = parseCoordinates(npcData)
                if coords then
                    return coords
                end
            end
        end
    end
    
    -- Try first exhibitor
    if dealershipData.cars_exhibitor then
        if next(dealershipData.cars_exhibitor) then
            for _, exhibitorData in pairs(dealershipData.cars_exhibitor) do
                local coords = parseCoordinates(exhibitorData)
                if coords then
                    return coords
                end
            end
        end
    end
    
    -- Try first marker
    if dealershipData.markers then
        if next(dealershipData.markers) then
            for _, markerData in pairs(dealershipData.markers) do
                local coords = parseCoordinates(markerData)
                if coords then
                    return coords
                end
            end
        end
    end
    
    return nil
end

-- ============================================================================
-- MARKER PROCESSING
-- ============================================================================

-- Process dealership markers
local function processMarkers(dealershipMarkers, dealershipId)
    local markerIds = {}
    
    if dealershipMarkers.markers then
        for markerId, markerData in pairs(dealershipMarkers.markers) do
            local markerCoords = parseCoordinates(markerData)
            if markerCoords then
                local fullMarkerId = string.format("%s_marker_%s", dealershipId, markerId)
                
                entityStorage.markers[fullMarkerId] = {
                    coords = markerCoords,
                    dealership = dealershipId,
                    data = markerData,
                    markerType = "general"
                }
                
                table.insert(markerIds, fullMarkerId)
            end
        end
    end
    
    return markerIds
end

-- ============================================================================
-- ZONE LOADING
-- ============================================================================

-- Load dealership zone
local function loadDealershipZone(dealershipId, dealershipData)
    local zoneData = entityStorage.zones[dealershipId]
    
    if zoneData and zoneData.loaded then
        return
    end
    
    local markers = dealershipData.markers or {}
    local stocks = dealershipData.stocks or {}
    
    -- Spawn NPCs
    if markers.npcs then
        if next(markers.npcs) then
            for _, npcConfig in pairs(markers.npcs) do
                spawnNPC(npcConfig, dealershipId)
            end
        end
    end
    
    -- Spawn exhibitor vehicles
    if markers.cars_exhibitor then
        if next(markers.cars_exhibitor) then
            for _, exhibitorConfig in pairs(markers.cars_exhibitor) do
                local allowedVehicles = exhibitorConfig.allowedVehicles or {}
                local vehicleModel = getRandomVehicleModel(stocks, allowedVehicles)
                
                if vehicleModel then
                    spawnExhibitorVehicle(exhibitorConfig, dealershipId, vehicleModel)
                end
            end
        end
    end
    
    -- Process markers
    local markerIds = processMarkers(markers, dealershipId)
    
    -- Create or update zone
    if zoneData then
        entityStorage.zones[dealershipId].loaded = true
        return
    end
    
    -- Create blip if center coords exist
    local centerCoords = getZoneCenterCoords(markers)
    
    if centerCoords then
        local blipConfig = dealershipData.blipConfig or {}
        
        local blipSprite = tonumber(blipConfig.sprite) or 326
        local blipColor = tonumber(blipConfig.color) or 3
        local blipScale = tonumber(blipConfig.scale) or 0.8
        
        local blip = AddBlipForCoord(centerCoords.x, centerCoords.y, centerCoords.z)
        SetBlipSprite(blip, blipSprite)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, blipScale)
        SetBlipColour(blip, blipColor)
        SetBlipAsShortRange(blip, true)
        
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString(dealershipData.name or locale("ui.admin_panel.title"))
        EndTextCommandSetBlipName(blip)
        
        entityStorage.zones[dealershipId] = {
            blip = blip,
            coords = centerCoords,
            loaded = true
        }
    else
        entityStorage.zones[dealershipId] = {
            blip = nil,
            coords = nil,
            loaded = true
        }
    end
end

-- Unload dealership zone
local function unloadDealershipZone(dealershipId)
    local zoneData = entityStorage.zones[dealershipId]
    if not zoneData then
        return
    end
    
    local blip = zoneData.blip
    local coords = zoneData.coords
    
    -- Delete NPCs
    for npcId, npcData in pairs(entityStorage.npcs) do
        if npcData.dealership == dealershipId then
            if DoesEntityExist(npcData.ped) then
                DeleteEntity(npcData.ped)
            end
            entityStorage.npcs[npcId] = nil
        end
    end
    
    -- Delete exhibitors
    for exhibitorId, exhibitorData in pairs(entityStorage.exhibitors) do
        if exhibitorData.dealership == dealershipId then
            if DoesEntityExist(exhibitorData.vehicle) then
                DeleteEntity(exhibitorData.vehicle)
            end
            entityStorage.exhibitors[exhibitorId] = nil
        end
    end
    
    -- Delete markers
    for markerId, markerData in pairs(entityStorage.markers) do
        if markerData.dealership == dealershipId then
            entityStorage.markers[markerId] = nil
        end
    end
    
    -- Preserve blip or delete zone
    if blip and DoesBlipExist(blip) then
        entityStorage.zones[dealershipId] = {
            blip = blip,
            coords = coords,
            loaded = false
        }
    else
        entityStorage.zones[dealershipId] = nil
    end
end

-- ============================================================================
-- BLIP MANAGEMENT
-- ============================================================================

-- Initialize all dealership blips
local function initializeDealershipBlips()
    for dealershipId, dealershipData in pairs(dealershipsData) do
        local zoneData = entityStorage.zones[dealershipId]
        
        if zoneData and zoneData.blip then
            goto continue
        end
        
        local markers = dealershipData.markers or {}
        local centerCoords = getZoneCenterCoords(markers)
        
        if centerCoords then
            local blipConfig = dealershipData.blipConfig or {}
            
            local blipSprite = tonumber(blipConfig.sprite) or 326
            local blipColor = tonumber(blipConfig.color) or 3
            local blipScale = tonumber(blipConfig.scale) or 0.8
            
            local blip = AddBlipForCoord(centerCoords.x, centerCoords.y, centerCoords.z)
            SetBlipSprite(blip, blipSprite)
            SetBlipDisplay(blip, 4)
            SetBlipScale(blip, blipScale)
            SetBlipColour(blip, blipColor)
            SetBlipAsShortRange(blip, true)
            
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString(dealershipData.name or locale("ui.admin_panel.title"))
            EndTextCommandSetBlipName(blip)
            
            entityStorage.zones[dealershipId] = {
                blip = blip,
                coords = centerCoords,
                loaded = false
            }
        end
        
        ::continue::
    end
end

-- ============================================================================
-- ZONE MANAGEMENT THREAD
-- ============================================================================

CreateThread(function()
    -- Wait for dealership data
    while true do
        if next(dealershipsData) then
            break
        end
        Wait(500)
    end
    
    initializeDealershipBlips()
    
    while true do
        local playerPed = cache.ped
        local playerCoords = GetEntityCoords(playerPed)
        
        for dealershipId, dealershipData in pairs(dealershipsData) do
            local shouldLoad = false
            local minDistance = math.huge
            
            -- Calculate distance to dealership
            if dealershipData.markers then
                for _, markerCategory in pairs(dealershipData.markers) do
                    if type(markerCategory) == "table" then
                        for _, markerData in pairs(markerCategory) do
                            local markerCoords = parseCoordinates(markerData)
                            if markerCoords then
                                local distance = #(playerCoords - vector3(markerCoords.x, markerCoords.y, markerCoords.z))
                                if distance < minDistance then
                                    minDistance = distance
                                end
                            end
                        end
                    end
                end
            end
            
            shouldLoad = minDistance <= Config.LoadDistance
            local isLoaded = entityStorage.zones[dealershipId] and entityStorage.zones[dealershipId].loaded
            
            if shouldLoad and not isLoaded then
                local zoneData = entityStorage.zones[dealershipId]
                if zoneData then
                    local blip = zoneData.blip
                    local coords = zoneData.coords
                    
                    loadDealershipZone(dealershipId, dealershipData)
                    
                    if blip and DoesBlipExist(blip) then
                        entityStorage.zones[dealershipId].blip = blip
                        entityStorage.zones[dealershipId].coords = coords
                    end
                else
                    loadDealershipZone(dealershipId, dealershipData)
                end
            elseif not shouldLoad and isLoaded then
                if minDistance > Config.UnloadDistance then
                    local blip = entityStorage.zones[dealershipId].blip
                    local coords = entityStorage.zones[dealershipId].coords
                    
                    unloadDealershipZone(dealershipId)
                    
                    if blip and DoesBlipExist(blip) then
                        entityStorage.zones[dealershipId] = {
                            blip = blip,
                            coords = coords,
                            loaded = false
                        }
                    end
                end
            end
        end
        
        Wait(Config.UpdateInterval)
    end
end)

-- ============================================================================
-- MARKER AND NPC RENDERING THREAD
-- ============================================================================

CreateThread(function()
    while true do
        local playerCoords = GetEntityCoords(cache.ped)
        local hasNearbyMarkers = false
        local markerCount = 0
        local npcCount = 0
        
        -- Render markers
        for _, markerData in pairs(entityStorage.markers or {}) do
            local markerCoords = vector3(markerData.coords.x, markerData.coords.y, markerData.coords.z)
            local distance = #(playerCoords - markerCoords)
            
            if distance <= 50.0 then
                hasNearbyMarkers = true
                
                DrawMarker(
                    2,
                    markerData.coords.x,
                    markerData.coords.y,
                    markerData.coords.z + 1,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    0.3, 0.3, 0.3,
                    0, 0, 0, 255,
                    false, false, 0, true
                )
                
                if distance <= 2.0 then
                    markerCount = markerCount + 1
                    
                    if IsControlJustReleased(0, 38) then
                        handlePress("marker")
                    end
                end
            end
        end
        
        -- Check NPC proximity
        for _, npcData in pairs(entityStorage.npcs or {}) do
            local npcCoords = vector3(npcData.coords.x, npcData.coords.y, npcData.coords.z)
            local distance = #(playerCoords - npcCoords)
            
            if distance <= 50.0 then
                hasNearbyMarkers = true
                
                if distance <= Config.NPCInteractDistance then
                    npcCount = npcCount + 1
                    
                    if IsControlJustReleased(0, 38) then
                        handlePress("npc")
                    end
                end
            end
        end
        
        -- Show/hide marker prompt
        if markerCount > 0 then
            if not uiState.marker then
                Custom.DrawText(locale("ui.help.interact"), "E")
                uiState.marker = true
            end
        else
            if uiState.marker then
                Custom.HideText()
                uiState.marker = false
            end
        end
        
        -- Show/hide NPC prompt
        if npcCount > 0 then
            if not uiState.npc then
                Custom.DrawText(locale("ui.help.interact"), "E")
                uiState.npc = true
            end
        else
            if uiState.npc then
                Custom.HideText()
                uiState.npc = false
            end
        end
        
        Wait(hasNearbyMarkers and 0 or 500)
    end
end)

-- ============================================================================
-- NEAREST DEALERSHIP DETECTION
-- ============================================================================

local function getNearestDealership()
    local playerCoords = GetEntityCoords(cache.ped)
    local nearest = nil
    local minDistance = math.huge
    
    for dealershipId, dealershipData in pairs(dealershipsData) do
        local markers = dealershipData.markers
        if markers then
            for _, markerCategory in pairs(markers) do
                if type(markerCategory) == "table" then
                    for _, markerData in pairs(markerCategory) do
                        local markerCoords = parseCoordinates(markerData)
                        if markerCoords then
                            local distance = #(playerCoords - vector3(markerCoords.x, markerCoords.y, markerCoords.z))
                            if distance < minDistance then
                                minDistance = distance
                                nearest = {
                                    id = dealershipId,
                                    data = dealershipData,
                                    distance = distance
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    
    return nearest
end

-- ============================================================================
-- STOCK NORMALIZATION
-- ============================================================================

local function normalizeStockData(stockData)
    local normalized = {}
    
    if not stockData or type(stockData) ~= "table" then
        return normalized
    end
    
    for categoryId, categoryData in pairs(stockData) do
        if type(categoryData) == "table" and categoryData.categoryStock then
            local vehicles = {}
            
            if type(categoryData.categoryStock) == "table" then
                for i = 1, #categoryData.categoryStock do
                    local vehicleData = categoryData.categoryStock[i]
                    
                    if type(vehicleData) == "table" and vehicleData.model then
                        local vehicle = {
                            stock = vehicleData.stock or 0,
                            stockEnabled = vehicleData.stockEnabled or false,
                            class = vehicleData.class or "A",
                            xp = vehicleData.xp or 0,
                            img = vehicleData.img or vehicleData.image or "",
                            model = vehicleData.model,
                            label = vehicleData.label or vehicleData.name or vehicleData.model,
                            price = vehicleData.price or 0,
                            financing = vehicleData.financing or false
                        }
                        
                        table.insert(vehicles, vehicle)
                    end
                end
            end
            
            if #vehicles > 0 then
                normalized[categoryId] = {
                    label = categoryData.label or categoryData.name or categoryId,
                    categoryStock = vehicles
                }
            end
        end
    end
    
    return normalized
end

-- ============================================================================
-- CAMERA ANIMATION THREAD
-- ============================================================================

CreateThread(function()
    while true do
        if activeCamera then
            if cameraConfig.isAnimating then
                local zoomDiff = math.abs(cameraConfig.zoom - cameraConfig.targetZoom)
                local rotationDiff = math.abs(cameraConfig.rotation - cameraConfig.targetRotation)
                local heightDiff = math.abs(cameraConfig.height - cameraConfig.targetHeight)
                
                if zoomDiff > 0.01 or rotationDiff > 0.01 or heightDiff > 0.01 then
                    cameraConfig.zoom = lerp(cameraConfig.zoom, cameraConfig.targetZoom, cameraConfig.smoothSpeed)
                    cameraConfig.rotation = lerp(cameraConfig.rotation, cameraConfig.targetRotation, cameraConfig.smoothSpeed)
                    cameraConfig.height = lerp(cameraConfig.height, cameraConfig.targetHeight, cameraConfig.smoothSpeed)
                    
                    local previewCoords = getCurrentPreviewCoords()
                    if previewCoords then
                        updateCameraPosition(previewCoords)
                    end
                else
                    cameraConfig.isAnimating = false
                    cameraConfig.zoom = cameraConfig.targetZoom
                    cameraConfig.rotation = cameraConfig.targetRotation
                    cameraConfig.height = cameraConfig.targetHeight
                end
            end
        end
        
        Wait(16)
    end
end)

-- ============================================================================
-- CAMERA FUNCTIONS
-- ============================================================================

-- Smooth camera transition
function smoothTransition(zoom, rotation, height, speed)
    if zoom then
        zoom = math.max(cameraConfig.minZoom, math.min(cameraConfig.maxZoom, zoom))
    end
    
    if height then
        height = math.max(cameraConfig.minHeight, math.min(cameraConfig.maxHeight, height))
    end
    
    cameraConfig.targetZoom = zoom or cameraConfig.targetZoom
    cameraConfig.targetRotation = rotation or cameraConfig.targetRotation
    cameraConfig.targetHeight = height or cameraConfig.targetHeight
    cameraConfig.smoothSpeed = speed or cameraConfig.smoothSpeed
    cameraConfig.isAnimating = true
end

-- Setup preview cameras
function setupCameras(dealershipInfo)
    local markers = dealershipInfo.data.markers
    local previewMarker = markers.car_preview[1]
    local spawnCoords = vec4(previewMarker.x, previewMarker.y, previewMarker.z, previewMarker.heading)
    
    local routingSuccess = lib.callback.await("zyra_dealership:routingBucketHandler", false, true)
    
    if routingSuccess then
        if previewVehicle then
            if not isPreviewVehicleSpawned then
                if DoesEntityExist(previewVehicle) then
                    DeleteVehicle(previewVehicle)
                    previewVehicle = nil
                    Wait(100)
                end
            end
        end
        
        local modelHash = GetHashKey(Config.DealershipMenu.defaultVehicleModel)
        
        RequestModel(modelHash)
        local timeout = 0
        while not HasModelLoaded(modelHash) and timeout < 50 do
            Wait(100)
            timeout = timeout + 1
        end
        
        if not HasModelLoaded(modelHash) then
            return nil
        end
        
        previewVehicle = CreateVehicle(modelHash, spawnCoords.x, spawnCoords.y, spawnCoords.z, spawnCoords.w, false, false)
        SetModelAsNoLongerNeeded(modelHash)
        SetVehicleDirtLevel(previewVehicle, 0.0)
        isPreviewVehicleSpawned = true
        
        Wait(500)
        
        setupPreviewCamera(spawnCoords)
        
        local savedZoom = cameraConfig.savedZoom or 1.0
        local savedRotation = cameraConfig.savedRotation or 0.0
        local savedHeight = cameraConfig.savedHeight or 1.0
        
        smoothTransition(savedZoom, savedRotation, savedHeight, 0.15)
    end
end

-- Setup preview camera
function setupPreviewCamera(spawnCoords)
    if activeCamera then
        DestroyCam(activeCamera, false)
    end
    
    activeCamera = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
    
    cameraConfig.zoom = cameraConfig.savedZoom or 1.0
    cameraConfig.rotation = cameraConfig.savedRotation or 0.0
    cameraConfig.height = cameraConfig.savedHeight or 1.0
    cameraConfig.targetZoom = cameraConfig.savedZoom or 1.0
    cameraConfig.targetRotation = cameraConfig.savedRotation or 0.0
    cameraConfig.targetHeight = cameraConfig.savedHeight or 1.0
    cameraConfig.isAnimating = false
    
    Wait(50)
    
    updateCameraPosition(spawnCoords)
    
    SetCamActive(activeCamera, true)
    RenderScriptCams(true, true, 1000, true, true)
end

-- Setup depth of field effect
function setupDepthOfField()
    if not activeCamera or not DoesEntityExist(previewVehicle) then
        return
    end
    
    SetCamUseShallowDofMode(activeCamera, true)
    
    local camCoords = GetCamCoord(activeCamera)
    local vehicleCoords = GetEntityCoords(previewVehicle)
    local distance = #(camCoords - vehicleCoords)
    local dofRange = 0.3
    
    SetCamNearDof(activeCamera, distance - dofRange)
    SetCamFarDof(activeCamera, distance + dofRange)
    SetCamDofStrength(activeCamera, 1.0)
    
    CreateThread(function()
        while DoesCamExist(activeCamera) do
            SetUseHiDof()
            Wait(0)
        end
    end)
end

-- Check camera collisions
function checkCameraCollisions(vehiclePos, cameraPos, distance)
    if not Config.Camera.enableCollisionCheck then
        local minHeight = vehiclePos.z + 0.5
        if cameraPos.z < minHeight then
            return vector3(cameraPos.x, cameraPos.y, minHeight)
        end
        return cameraPos
    end
    
    local minHeight = vehiclePos.z + 0.5
    local groundZ = vehiclePos.z - 2.0
    
    local foundGround, groundHeight = GetGroundZFor_3dCoord(cameraPos.x, cameraPos.y, cameraPos.z + 10.0, false)
    if foundGround and groundHeight then
        groundZ = groundHeight + 0.5
    end
    
    if cameraPos.z < groundZ then
        cameraPos = vector3(cameraPos.x, cameraPos.y, groundZ)
    end
    
    local rayHandle = StartShapeTestRay(
        vehiclePos.x, vehiclePos.y, vehiclePos.z,
        cameraPos.x, cameraPos.y, cameraPos.z,
        -1, previewVehicle, 0
    )
    
    local _, hit, hitCoords = GetShapeTestResult(rayHandle)
    
    if hit == 1 and hitCoords then
        local hitDistance = #(hitCoords - vehiclePos)
        local adjustedDistance = math.max(hitDistance - 0.5, 1.0)
        
        local direction = (cameraPos - vehiclePos) / #(cameraPos - vehiclePos)
        local newPos = vehiclePos + (direction * adjustedDistance)
        
        local foundGround2, groundHeight2 = GetGroundZFor_3dCoord(newPos.x, newPos.y, newPos.z + 10.0, false)
        if foundGround2 and groundHeight2 then
            if newPos.z < groundHeight2 + 0.5 then
                newPos = vector3(newPos.x, newPos.y, groundHeight2 + 0.5)
            end
        end
        
        if newPos.z < minHeight then
            newPos = vector3(newPos.x, newPos.y, minHeight)
        end
        
        return newPos
    end
    
    if cameraPos.z < minHeight then
        return vector3(cameraPos.x, cameraPos.y, minHeight)
    end
    
    return cameraPos
end

-- Update camera position
function updateCameraPosition(vehicleCoords)
    if not activeCamera or not vehicleCoords then
        return
    end
    
    local distance = cameraConfig.baseDistance / cameraConfig.zoom
    local angle = math.rad(cameraConfig.rotation)
    
    local camX = vehicleCoords.x + (math.cos(angle) * distance)
    local camY = vehicleCoords.y + (math.sin(angle) * distance)
    local camZ = vehicleCoords.z + cameraConfig.height
    
    local vehiclePos = vector3(vehicleCoords.x, vehicleCoords.y, vehicleCoords.z)
    local adjustedPos = checkCameraCollisions(vehiclePos, vector3(camX, camY, camZ), distance)
    
    SetFocusEntity(previewVehicle)
    SetCamCoord(activeCamera, adjustedPos.x, adjustedPos.y, adjustedPos.z)
    PointCamAtCoord(activeCamera, vehicleCoords.x, vehicleCoords.y, vehicleCoords.z + 0.5)
    
    local finalDistance = #(adjustedPos - vehiclePos)
    updateDepthOfField(finalDistance)
end

-- Update depth of field (placeholder)
function updateDepthOfField(distance)
    -- Depth of field update logic
end

-- ============================================================================
-- NUI CALLBACKS
-- ============================================================================

-- Change vehicle preview
RegisterNUICallback("zyra_dealerships:ui:changeVehiclePreview", function(data, cb)
    local modelHash = GetHashKey(data.model)
    local spawnCoords = getCurrentPreviewCoords()
    
    if not spawnCoords then
        local nearestDealership = getNearestDealership()
        if nearestDealership then
            if nearestDealership.data.markers and nearestDealership.data.markers.car_preview then
                local previewMarker = nearestDealership.data.markers.car_preview[1]
                spawnCoords = vec4(previewMarker.x, previewMarker.y, previewMarker.z, previewMarker.heading)
            end
        else
            spawnCoords = vec4(0.0, 0.0, 0.0, 0.0)
        end
    end
    
    cameraConfig.savedZoom = cameraConfig.zoom
    cameraConfig.savedRotation = cameraConfig.rotation
    cameraConfig.savedHeight = cameraConfig.height
    
    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteVehicle(previewVehicle)
        Wait(100)
    end
    
    RequestModel(modelHash)
    while not HasModelLoaded(modelHash) do
        Wait(1)
    end
    
    previewVehicle = CreateVehicle(modelHash, spawnCoords.x, spawnCoords.y, spawnCoords.z, spawnCoords.w, false, false)
    SetModelAsNoLongerNeeded(modelHash)
    SetVehicleDirtLevel(previewVehicle, 0.0)
    
    Wait(150)
    
    local savedZoom = cameraConfig.savedZoom or 1.0
    local savedRotation = cameraConfig.savedRotation or 0.0
    local savedHeight = cameraConfig.savedHeight or 1.0
    
    smoothTransition(savedZoom, savedRotation, savedHeight, 0.15)
    
    local stats = {
        power = GetVehicleModelEstimatedMaxSpeed(GetEntityModel(previewVehicle)) or 0,
        high_speed = GetVehicleModelEstimatedMaxSpeed(GetEntityModel(previewVehicle)) or 0,
        acceleration = GetVehicleAcceleration(previewVehicle) or 0,
        braking = GetVehicleMaxBraking(previewVehicle) or 0
    }
    
    cb({
        power = stats.power,
        high_speed = stats.high_speed,
        acceleration = stats.acceleration,
        braking = stats.braking
    })
end)

-- Update camera controls
RegisterNUICallback("zyra_dealerships:ui:updateCameraControls", function(data, cb)
    local speed = data.speed or 0.1
    
    if data.zoom then
        data.zoom = math.max(cameraConfig.minZoom, math.min(cameraConfig.maxZoom, data.zoom))
        cameraConfig.savedZoom = data.zoom
    end
    
    if data.height then
        data.height = math.max(cameraConfig.minHeight, math.min(cameraConfig.maxHeight, data.height))
        cameraConfig.savedHeight = data.height
    end
    
    if data.rotation then
        cameraConfig.savedRotation = data.rotation
    end
    
    if speed > 0.1 then
        cameraConfig.zoom = data.zoom or cameraConfig.zoom
        cameraConfig.rotation = data.rotation or cameraConfig.rotation
        cameraConfig.height = data.height or cameraConfig.height
        cameraConfig.targetZoom = cameraConfig.zoom
        cameraConfig.targetRotation = cameraConfig.rotation
        cameraConfig.targetHeight = cameraConfig.height
        cameraConfig.isAnimating = false
        
        local previewCoords = getCurrentPreviewCoords()
        if previewCoords then
            updateCameraPosition(previewCoords)
        end
    else
        smoothTransition(data.zoom, data.rotation, data.height, speed)
    end
    
    cb("ok")
end)

-- Get current preview coordinates
function getCurrentPreviewCoords()
    if previewVehicle then
        local coords = GetEntityCoords(previewVehicle)
        local heading = GetEntityHeading(previewVehicle)
        return vec4(coords.x, coords.y, coords.z, heading)
    end
    return nil
end

-- Cleanup preview camera
function cleanupPreviewCamera()
    cameraConfig.isAnimating = false
    
    if activeCamera then
        SetCamActive(activeCamera, false)
        RenderScriptCams(false, true, 1000, true, true)
        DestroyCam(activeCamera, false)
        activeCamera = nil
    end
    
    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteVehicle(previewVehicle)
        previewVehicle = nil
    end
    
    isPreviewVehicleSpawned = false
end

-- ============================================================================
-- INTERACTION HANDLER
-- ============================================================================

function handlePress(interactionType)
    if interactionType == "npc" then
        local nearestDealership = getNearestDealership()
        
        if not nearestDealership then
            if Custom and Custom.Notify then
                Custom.Notify(locale("notifications.no_nearby_dealership"), "error")
            end
            return
        end
        
        local stockData = normalizeStockData(nearestDealership.data.stocks)
        
        if not stockData or not next(stockData) then
            Custom.Notify(locale("notifications.no_vehicles_available"), "error")
            return
        end
        
        setupCameras(nearestDealership)
        
        local categoryCount = 0
        local vehicleCount = 0
        
        for _, categoryData in pairs(stockData) do
            categoryCount = categoryCount + 1
            vehicleCount = vehicleCount + #categoryData.categoryStock
        end
        
        SendNUIMessage({
            action = "openDealership",
            dealershipMenu = {
                visible = true,
                dealershipStock = stockData,
                dealershipInfo = {
                    id = nearestDealership.id,
                    name = nearestDealership.data.name or "Concesionario",
                    type = nearestDealership.data.type or "dealership",
                    interactionType = interactionType,
                    updateTime = lastUpdateTime,
                    settings = nearestDealership.data.settings or {
                        allowTestDrive = true,
                        testDriveTime = 5
                    }
                }
            }
        })
        
        SetNuiFocus(true, true)
    end
end

-- ============================================================================
-- COLOR CUSTOMIZATION
-- ============================================================================

RegisterNUICallback("zyra_dealerships:ui:changePrimary", function(data, cb)
    local r, g, b = data.r, data.g, data.b
    local vehicle = previewVehicle
    
    if DoesEntityExist(vehicle) then
        vehicleColors.primary = {r = r, g = g, b = b}
        SetVehicleCustomPrimaryColour(vehicle, r, g, b)
        cb("ok")
    else
        cb("error")
    end
end)

RegisterNUICallback("zyra_dealerships:ui:changeSecondary", function(data, cb)
    local r, g, b = data.r, data.g, data.b
    local vehicle = previewVehicle
    
    if DoesEntityExist(vehicle) then
        vehicleColors.secondary = {r = r, g = g, b = b}
        SetVehicleCustomSecondaryColour(vehicle, r, g, b)
        cb("ok")
    else
        cb("error")
    end
end)

-- ============================================================================
-- SERVER DATA EVENTS
-- ============================================================================

RegisterNetEvent("zyra_dealerships:updateAll", function(newData, updateTime)
    cleanupAllEntities()
    dealershipsData = newData
    lastUpdateTime = updateTime
end)

local function reloadAllZones()
    local preservedZones = {}
    
    for zoneId in pairs(entityStorage.zones) do
        preservedZones[zoneId] = true
    end
    
    cleanupAllEntities()
    
    for zoneId in pairs(preservedZones) do
        local dealershipData = dealershipsData[zoneId]
        if dealershipData then
            loadDealershipZone(zoneId, dealershipData)
        end
    end
end

RegisterNetEvent("zyra_dealerships:receiveData", function(newData, updateTime)
    local oldData = dealershipsData
    dealershipsData = newData
    lastUpdateTime = updateTime
    
    if next(oldData) then
        reloadAllZones()
    end
end)

RegisterNetEvent("zyra_dealerships:updateBlips", function()
    for dealershipId, dealershipData in pairs(dealershipsData) do
        local zoneData = entityStorage.zones[dealershipId]
        
        if zoneData and zoneData.blip then
            if DoesBlipExist(zoneData.blip) then
                local blipConfig = dealershipData.blipConfig or {}
                
                local blipSprite = tonumber(blipConfig.sprite) or 326
                local blipColor = tonumber(blipConfig.color) or 3
                local blipScale = tonumber(blipConfig.scale) or 0.8
                
                SetBlipSprite(zoneData.blip, blipSprite)
                SetBlipColour(zoneData.blip, blipColor)
                SetBlipScale(zoneData.blip, blipScale)
                
                BeginTextCommandSetBlipName("STRING")
                AddTextComponentString(dealershipData.name or locale("ui.admin_panel.title"))
                EndTextCommandSetBlipName(zoneData.blip)
            end
        end
    end
end)

-- ============================================================================
-- TEST DRIVE
-- ============================================================================

RegisterNUICallback("zyra_dealerships:ui:testDriveVehicle", function(data, cb)
    local playerStartCoords = GetEntityCoords(cache.ped)
    local nearestDealership = getNearestDealership()
    
    if not nearestDealership then
        cb(false)
        return
    end
    
    local testDriveMarker = nearestDealership.data.markers.car_testdrive[1]
    
    local routingSuccess = lib.callback.await("zyra_dealership:routingBucketHandler", false, true)
    if not routingSuccess then
        cb(false)
        return
    end
    
    if testDriveVehicle and DoesEntityExist(testDriveVehicle) then
        SetEntityAsMissionEntity(testDriveVehicle, true, true)
        DeleteVehicle(testDriveVehicle)
        testDriveVehicle = false
    end
    
    local modelHash = GetHashKey(data.model)
    
    RequestModel(modelHash)
    local timeout = 0
    while not HasModelLoaded(modelHash) and timeout < 50 do
        Wait(100)
        timeout = timeout + 1
    end
    
    if not HasModelLoaded(modelHash) then
        cb(false)
        return
    end
    
    testDriveVehicle = CreateVehicle(modelHash, testDriveMarker.x, testDriveMarker.y, testDriveMarker.z, testDriveMarker.heading, false, false)
    
    DoScreenFadeOut(500)
    
    if not DoesEntityExist(testDriveVehicle) then
        SetModelAsNoLongerNeeded(modelHash)
        DoScreenFadeIn(2000)
        cb(false)
        return
    end
    
    if not vehicleColors.primary or not vehicleColors.secondary then
        vehicleColors.primary = {r = 255, g = 255, b = 255}
        vehicleColors.secondary = {r = 255, g = 255, b = 255}
    end
    
    local primaryR = vehicleColors.primary.r
    local primaryG = vehicleColors.primary.g
    local primaryB = vehicleColors.primary.b
    local secondaryR = vehicleColors.secondary.r
    local secondaryG = vehicleColors.secondary.g
    local secondaryB = vehicleColors.secondary.b
    
    SetModelAsNoLongerNeeded(modelHash)
    SetEntityAsMissionEntity(testDriveVehicle, true, true)
    SetVehicleOnGroundProperly(testDriveVehicle)
    SetVehicleNumberPlateText(testDriveVehicle, Config.TestDrive.plate)
    TaskWarpPedIntoVehicle(cache.ped, testDriveVehicle, -1)
    SetVehicleEngineOn(testDriveVehicle, true, true, false)
    SetVehicleUndriveable(testDriveVehicle, false)
    SetVehicleCustomPrimaryColour(testDriveVehicle, primaryR, primaryG, primaryB)
    SetVehicleCustomSecondaryColour(testDriveVehicle, secondaryR, secondaryG, secondaryB)
    SetVehicleDirtLevel(testDriveVehicle, 0.0)
    
    DoScreenFadeIn(100)
    
    CreateThread(function()
        while testDriveVehicle and DoesEntityExist(testDriveVehicle) do
            Wait(500)
            
            if not IsPedInVehicle(cache.ped, testDriveVehicle, false) then
                SetEntityAsMissionEntity(testDriveVehicle, true, true)
                DeleteVehicle(testDriveVehicle)
                testDriveVehicle = false
                
                DoScreenFadeOut(500)
                SendNUIMessage({action = "closeTestDrive"})
                Wait(500)
                SetEntityCoords(cache.ped, playerStartCoords.x, playerStartCoords.y, playerStartCoords.z)
                Wait(1000)
                DoScreenFadeIn(1000)
                
                if Custom and Custom.Notify then
                    Custom.Notify(locale("notifications.test_drive_cancelled"), "error")
                end
                
                lib.callback.await("zyra_dealership:routingBucketHandler", false)
                break
            end
        end
    end)
    
    local testDriveTime = (nearestDealership.data.settings and nearestDealership.data.settings.testDriveTime or 5) * 60 * 1000
    
    SetTimeout(testDriveTime, function()
        if DoesEntityExist(testDriveVehicle) then
            DoScreenFadeOut(0)
            Wait(500)
            
            SetEntityAsMissionEntity(testDriveVehicle, true, true)
            DeleteVehicle(testDriveVehicle)
            testDriveVehicle = false
            
            SetEntityCoords(cache.ped, playerStartCoords.x, playerStartCoords.y, playerStartCoords.z)
            Wait(2000)
            DoScreenFadeIn(2000)
            
            if Custom and Custom.Notify then
                Custom.Notify(locale("notifications.test_drive_finished"), "success")
            end
            
            SendNUIMessage({action = "closeTestDrive"})
            lib.callback.await("zyra_dealership:routingBucketHandler", false)
        end
    end)
    
    cb({
        success = true,
        timer = testDriveTime
    })
end)

-- ============================================================================
-- VEHICLE PURCHASE
-- ============================================================================

RegisterNUICallback("zyra_dealerships:ui:purchaseVehicle", function(data, cb)
    local nearestDealership = getNearestDealership()
    
    if not nearestDealership then
        cb(false)
        return
    end
    
    local deliveryMarker = nearestDealership.data.markers.car_delivery[1]
    
    local purchaseResult = lib.callback.await("zyra_dealerships:sv:purchaseVehicle", false, data)
    
    if purchaseResult and purchaseResult.success then
        SetNuiFocus(false, false)
        
        if not purchaseResult.plate then
            Custom.Notify(locale("notifications.error_purchasing_vehicle") .. ": " .. purchaseResult.error, "error")
            return cb({
                success = false,
                message = "Error al comprar el vehículo: " .. purchaseResult.error
            })
        end
        
        DoScreenFadeOut(500)
        Wait(500)
        
        Custom.Notify(locale("notifications.vehicle_purchased"), "success")
        
        local modelHash = GetHashKey(data.vehicleModel)
        
        RequestModel(modelHash)
        local timeout = 0
        while not HasModelLoaded(modelHash) and timeout < 50 do
            Wait(100)
            timeout = timeout + 1
        end
        
        if not HasModelLoaded(modelHash) then
            Custom.Notify(locale("notifications.error_loading_vehicle"), "error")
            return cb({
                success = false,
                message = "Error al cargar el vehículo"
            })
        end
        
        local licensePlate = purchaseResult.plate
        local purchasedVehicle = nil
        
        if Config.VehiclePurchase.spawnVehicle then
            purchasedVehicle = CreateVehicle(modelHash, deliveryMarker.x, deliveryMarker.y, deliveryMarker.z, deliveryMarker.heading, true, false)
            
            if not DoesEntityExist(purchasedVehicle) then
                Custom.Notify(locale("notifications.error_creating_vehicle"), "error")
                return cb({
                    success = false,
                    message = "Error al crear el vehículo"
                })
            end
            
            SetModelAsNoLongerNeeded(modelHash)
            SetVehicleOnGroundProperly(purchasedVehicle)
            SetVehicleNumberPlateText(purchasedVehicle, licensePlate)
            SetEntityAsMissionEntity(purchasedVehicle, true, true)
            TaskWarpPedIntoVehicle(cache.ped, purchasedVehicle, -1)
            SetVehicleEngineOn(purchasedVehicle, true, true, false)
            SetVehicleUndriveable(purchasedVehicle, false)
            SetVehicleDirtLevel(purchasedVehicle, 0.0)
            
            if vehicleColors and next(vehicleColors) then
                SetVehicleCustomPrimaryColour(purchasedVehicle, vehicleColors.primary.r, vehicleColors.primary.g, vehicleColors.primary.b)
                SetVehicleCustomSecondaryColour(purchasedVehicle, vehicleColors.secondary.r, vehicleColors.secondary.g, vehicleColors.secondary.b)
            end
            
            Wait(200)
            
            local vehicleProps = Custom.GetVehicleProps(purchasedVehicle)
            
            local dbResult = lib.callback.await("zyra_dealerships:sv:addVehicleToDatabase", false, {
                vehicleModel = data.vehicleModel,
                plate = licensePlate,
                props = vehicleProps
            })
            
            if Config.Debug then
                print("^2[ZYRA DEALERSHIPS] ^7Resultado DB:", json.encode(dbResult))
            end
            
            if Config.VehiclePurchase.giveKeysOnPurchase then
                Custom.GiveKeys(purchasedVehicle, licensePlate)
            end
            
            cleanupPreviewCamera()
        else
            SetModelAsNoLongerNeeded(modelHash)
            
            local vehicleProps = {
                model = GetHashKey(data.vehicleModel),
                plate = licensePlate,
                bodyHealth = 1000.0,
                engineHealth = 1000.0,
                fuelLevel = 100.0,
                dirtLevel = 0.0,
                color1 = data.primaryColor,
                color2 = data.secondaryColor
            }
            
            local dbResult = lib.callback.await("zyra_dealerships:sv:addVehicleToDatabase", false, {
                vehicleModel = data.vehicleModel,
                plate = licensePlate,
                props = vehicleProps
            })
            
            if Config.Debug then
                print("^2[ZYRA DEALERSHIPS] ^7Resultado DB:", json.encode(dbResult))
            end
        end
        
        DoScreenFadeIn(2000)
        
        return cb({
            success = true,
            message = "Vehículo comprado con éxito"
        })
    else
        local errorMessage = (purchaseResult and purchaseResult.error) or locale("errors.general")
        
        Custom.Notify(locale("notifications.error_purchasing_vehicle") .. ": " .. errorMessage, "error")
        
        if previewVehicle and DoesEntityExist(previewVehicle) then
            -- Keep preview active
        else
            local dealership = getNearestDealership()
            if dealership then
                setupCameras(dealership)
            end
        end
        
        return cb({
            success = false,
            message = errorMessage
        })
    end
end)

-- ============================================================================
-- DATA SYNC THREADS
-- ============================================================================

CreateThread(function()
    while true do
        if next(dealershipsData) then
            local success, serverData = pcall(function()
                return lib.callback.await("zyra_dealerships:getDealershipsData", false, lastUpdateTime)
            end)
            
            if success and serverData then
                if serverData.fullUpdate then
                    if serverData.dealerships then
                        local oldData = dealershipsData
                        dealershipsData = serverData.dealerships
                        lastUpdateTime = serverData.updateTime
                        
                        if next(oldData) then
                            reloadAllZones()
                        end
                    end
                end
            end
        end
        
        Wait(30000)
    end
end)

CreateThread(function()
    while true do
        if cache.ped and cache.ped ~= 0 then
            break
        end
        Wait(100)
    end
    
    Wait(1000)
    
    local success, initialData = pcall(function()
        return lib.callback.await("zyra_dealerships:getDealershipsData", false, 0)
    end)
    
    if success and initialData then
        if initialData.dealerships then
            dealershipsData = initialData.dealerships
            lastUpdateTime = initialData.updateTime or GetGameTimer()
        end
    else
        Wait(1000)
        TriggerServerEvent("zyra_dealerships:requestInitialData")
    end
end)

-- ============================================================================
-- RESOURCE CLEANUP
-- ============================================================================

AddEventHandler("onResourceStop", function(resourceName)
    local currentResource = GetCurrentResourceName()
    if resourceName == currentResource then
        for _, pedEntity in ipairs(createdPeds) do
            if DoesEntityExist(pedEntity) then
                DeletePed(pedEntity)
            end
        end
    end
end)