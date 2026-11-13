-- Zyra Dealerships - Setup Creator Script
-- This script provides visual placement tools for dealership setup

-- ============================================================================
-- GLOBAL STATE AND CONFIGURATION
-- ============================================================================

-- Storage for all placement points
local placementData = {
    cars_exhibitor = {},
    car_testdrive = {},
    car_delivery = {},
    car_preview = {},
    npcs = {},
    markers = {}
}

-- Active preview entities
local previewVehicle = nil
local previewPed = nil

-- Current rotation heading
local currentHeading = 0.0

-- Current placement mode/stage
local currentPlacementMode = "car_exhibitor"

-- Current stage index in the menu
local currentStageIndex = 1

-- Available placement modes in order
local placementModes = {
    "car_exhibitor",
    "car_testdrive",
    "car_delivery",
    "car_preview",
    "npc",
    "markers"
}

-- ============================================================================
-- PREVIEW UPDATE FUNCTION
-- ============================================================================

-- Update preview entity position and visual indicators
function UpdatePreview()
    local hit, hitCoords, entityHit = RayCastGamePlayCamera(1000.0)
    
    -- Check if raycast hit something (hit == 1 means success)
    if hit == 1 and hitCoords then
        -- Handle vehicle placement modes
        if currentPlacementMode == "car_exhibitor" or 
           currentPlacementMode == "car_testdrive" or 
           currentPlacementMode == "car_delivery" or 
           currentPlacementMode == "car_preview" then
            
            -- Create or update preview vehicle
            if not previewVehicle or not DoesEntityExist(previewVehicle) then
                local modelHash = GetHashKey(Config.SetupMenu.vehiclePlacing)
                
                RequestModel(modelHash)
                while not HasModelLoaded(modelHash) do
                    Wait(1)
                end
                
                previewVehicle = CreateVehicle(
                    modelHash,
                    hitCoords.x,
                    hitCoords.y,
                    hitCoords.z,
                    currentHeading,
                    false,
                    false
                )
                
                SetEntityAlpha(previewVehicle, 150, false)
                SetEntityCollision(previewVehicle, false, false)
                FreezeEntityPosition(previewVehicle, true)
                SetVehicleDoorsLocked(previewVehicle, 2)
                SetModelAsNoLongerNeeded(modelHash)
            else
                -- Update existing preview vehicle position
                SetEntityCoords(
                    previewVehicle,
                    hitCoords.x,
                    hitCoords.y,
                    hitCoords.z,
                    false, false, false, true
                )
                SetEntityHeading(previewVehicle, currentHeading)
            end
            
            -- Draw green line from player to preview
            local playerCoords = GetEntityCoords(cache.ped)
            DrawLine(
                playerCoords.x,
                playerCoords.y,
                playerCoords.z,
                hitCoords.x,
                hitCoords.y,
                hitCoords.z + 1.0,
                0, 255, 0, 255
            )
            
        -- Handle NPC placement mode
        elseif currentPlacementMode == "npc" then
            
            -- Create or update preview ped
            if not previewPed or not DoesEntityExist(previewPed) then
                local modelHash = GetHashKey("mp_m_freemode_01")
                
                RequestModel(modelHash)
                while not HasModelLoaded(modelHash) do
                    Wait(1)
                end
                
                previewPed = CreatePed(
                    4,
                    modelHash,
                    hitCoords.x,
                    hitCoords.y,
                    hitCoords.z,
                    currentHeading,
                    false,
                    true
                )
                
                SetEntityAlpha(previewPed, 150, false)
                SetEntityCollision(previewPed, false, false)
                FreezeEntityPosition(previewPed, true)
                SetBlockingOfNonTemporaryEvents(previewPed, true)
                SetModelAsNoLongerNeeded(modelHash)
            else
                -- Update existing preview ped position
                SetEntityCoords(
                    previewPed,
                    hitCoords.x,
                    hitCoords.y,
                    hitCoords.z,
                    false, false, false, true
                )
                SetEntityHeading(previewPed, currentHeading)
            end
            
            -- Draw blue line from player to preview
            local playerCoords = GetEntityCoords(cache.ped)
            DrawLine(
                playerCoords.x,
                playerCoords.y,
                playerCoords.z,
                hitCoords.x,
                hitCoords.y,
                hitCoords.z + 1.0,
                0, 0, 255, 255
            )
            
        -- Handle marker placement mode
        elseif currentPlacementMode == "markers" then
            
            -- Draw preview marker
            DrawMarker(
                2,
                hitCoords.x,
                hitCoords.y,
                hitCoords.z + 1,
                0.0, 0.0, 0.0,
                0.0, 0.0, 0.0,
                0.3, 0.3, 0.3,
                0, 0, 0, 255,
                false, false, 0, true
            )
            
            -- Draw red line from player to marker
            local playerCoords = GetEntityCoords(cache.ped)
            DrawLine(
                playerCoords.x,
                playerCoords.y,
                playerCoords.z,
                hitCoords.x,
                hitCoords.y,
                hitCoords.z,
                255, 0, 0, 255
            )
        end
    end
end

-- ============================================================================
-- ROTATION HANDLING
-- ============================================================================

-- Handle rotation controls for preview entities
function HandleRotation()
    local slowRotation = 1.0
    local fastRotation = 15.0
    local rotationSpeed = fastRotation
    
    -- Use slower rotation when shift is held
    if IsControlPressed(0, 21) then -- Left Shift
        rotationSpeed = slowRotation
    end
    
    -- Only allow rotation for vehicle/NPC placements
    if currentPlacementMode == "car_exhibitor" or
       currentPlacementMode == "car_testdrive" or
       currentPlacementMode == "car_delivery" or
       currentPlacementMode == "npc" or
       currentPlacementMode == "car_preview" then
        
        -- Rotate right (Mouse Wheel Down / Numpad -)
        if IsControlJustPressed(0, 14) then
            currentHeading = currentHeading + rotationSpeed
            if currentHeading >= 360.0 then
                currentHeading = currentHeading - 360.0
            end
        
        -- Rotate left (Mouse Wheel Up / Numpad +)
        elseif IsControlJustPressed(0, 15) then
            currentHeading = currentHeading - rotationSpeed
            if currentHeading < 0.0 then
                currentHeading = currentHeading + 360.0
            end
        end
    end
end

-- ============================================================================
-- PLACEMENT FUNCTION
-- ============================================================================

-- Place the current element at the targeted position
function PlaceCurrentStageElement()
    local hit, hitCoords, entityHit = RayCastGamePlayCamera(1000.0)
    
    -- Check if raycast hit something (hit == 1 means success)
    if hit == 1 and hitCoords then
        -- Handle car exhibitor placement
        if currentPlacementMode == "car_exhibitor" then
            table.insert(placementData.cars_exhibitor, {
                x = hitCoords.x,
                y = hitCoords.y,
                z = hitCoords.z,
                heading = currentHeading,
                type = "exhibitor"
            })
        
        -- Handle test drive placement
        elseif currentPlacementMode == "car_testdrive" then
            -- Limit to 1 test drive point
            if #placementData.car_testdrive >= 1 then
                PlaySoundFrontend(-1, "ERROR", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
                return
            end
            
            table.insert(placementData.car_testdrive, {
                x = hitCoords.x,
                y = hitCoords.y,
                z = hitCoords.z,
                heading = currentHeading,
                type = "testdrive"
            })
        
        -- Handle delivery placement
        elseif currentPlacementMode == "car_delivery" then
            -- Limit to 1 delivery point
            if #placementData.car_delivery >= 1 then
                PlaySoundFrontend(-1, "ERROR", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
                return
            end
            
            table.insert(placementData.car_delivery, {
                x = hitCoords.x,
                y = hitCoords.y,
                z = hitCoords.z,
                heading = currentHeading,
                type = "delivery"
            })
        
        -- Handle preview placement
        elseif currentPlacementMode == "car_preview" then
            -- Limit to 1 preview point
            if #placementData.car_preview >= 1 then
                PlaySoundFrontend(-1, "ERROR", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
                return
            end
            
            table.insert(placementData.car_preview, {
                x = hitCoords.x,
                y = hitCoords.y,
                z = hitCoords.z,
                heading = currentHeading,
                type = "preview"
            })
        
        -- Handle NPC placement
        elseif currentPlacementMode == "npc" then
            -- Limit to 1 NPC
            if #placementData.npcs >= 1 then
                PlaySoundFrontend(-1, "ERROR", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
                return
            end
            
            table.insert(placementData.npcs, {
                x = hitCoords.x,
                y = hitCoords.y,
                z = hitCoords.z,
                heading = currentHeading
            })
        
        -- Handle marker placement
        elseif currentPlacementMode == "markers" then
            table.insert(placementData.markers, {
                x = hitCoords.x,
                y = hitCoords.y,
                z = hitCoords.z
            })
        end
        
        -- Success feedback
        PlaySoundFrontend(-1, "SELECT", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
        
        -- Update UI
        SendNUIMessage({
            action = "updatePoints",
            data = placementData
        })
    else
        -- Error feedback if no valid hit
        PlaySoundFrontend(-1, "ERROR", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
    end
end

-- ============================================================================
-- DELETION FUNCTION
-- ============================================================================

-- Delete a specific placement point
function DeleteCreatorPoint(locationType, pointIndex)
    if placementData[locationType] then
        if placementData[locationType][pointIndex + 1] then
            table.remove(placementData[locationType], pointIndex + 1)
            
            PlaySoundFrontend(-1, "DELETE", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
            
            -- Update UI
            SendNUIMessage({
                action = "updatePoints",
                data = placementData
            })
        end
    end
end

-- ============================================================================
-- CLEANUP FUNCTION
-- ============================================================================

-- Clean up preview entities
function CleanupPreviews()
    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteEntity(previewVehicle)
        previewVehicle = nil
    end
    
    if previewPed and DoesEntityExist(previewPed) then
        DeleteEntity(previewPed)
        previewPed = nil
    end
end

-- ============================================================================
-- MAIN SETUP FUNCTION
-- ============================================================================

-- Setup individual location placement mode
function setupIndividualLocation(dealershipId, locationType, existingData, completionCallback)
    local isActive = true
    existingData = existingData or {}
    
    -- Map location types to placement modes
    local locationTypeMap = {
        cars_exhibitor = "car_exhibitor",
        car_testdrive = "car_testdrive",
        car_delivery = "car_delivery",
        car_preview = "car_preview",
        npcs = "npc",
        markers = "markers"
    }
    
    -- Set current placement mode
    currentPlacementMode = locationTypeMap[locationType] or "car_exhibitor"
    currentHeading = 0.0
    
    -- Initialize placement data with existing data
    placementData = {
        cars_exhibitor = existingData.cars_exhibitor or {},
        car_testdrive = existingData.car_testdrive or {},
        car_delivery = existingData.car_delivery or {},
        car_preview = existingData.car_preview or {},
        npcs = existingData.npcs or {},
        markers = existingData.markers or {}
    }
    
    -- Find current stage index
    for index, mode in ipairs(placementModes) do
        if mode == currentPlacementMode then
            currentStageIndex = index
            break
        end
    end
    
    -- Notify UI to enter placement mode
    SendNUIMessage({
        action = "individualLocationMode",
        locationType = locationType,
        currentStage = currentPlacementMode,
        data = placementData
    })
    
    -- Main placement loop
    while isActive do
        local waitTime = 0
        
        -- Update rotation and preview
        HandleRotation()
        UpdatePreview()
        
        -- Place element (E key)
        if IsControlJustPressed(0, 38) then
            PlaceCurrentStageElement()
            waitTime = 200
        
        -- Confirm placement (Enter / Numpad Enter)
        elseif IsControlJustPressed(0, 191) then
            -- Check if at least one point is placed
            if not placementData[locationType] or #placementData[locationType] == 0 then
                PlaySoundFrontend(-1, "ERROR", "HUD_FRONTEND_DEFAULT_SOUNDSET", false)
            else
                -- Prepare data for callback
                local resultData = {
                    dealershipId = dealershipId,
                    locationType = locationType,
                    locations = placementData[locationType]
                }
                
                -- Call completion callback
                completionCallback(resultData)
                
                -- Cleanup and exit
                CleanupPreviews()
                isActive = false
                
                -- Reset placement data
                placementData = {
                    cars_exhibitor = {},
                    car_testdrive = {},
                    car_delivery = {},
                    car_preview = {},
                    npcs = {},
                    markers = {}
                }
                
                -- Restore NUI focus
                SetNuiFocus(true, true)
                
                -- Notify UI
                SendNUIMessage({
                    action = "individualLocationFinished"
                })
                
                -- Success sound
                PlaySoundFrontend(-1, "MEDAL_UP", "HUD_MINI_GAME_SOUNDSET", false)
                break
            end
        
        -- Cancel placement (Backspace)
        elseif IsControlJustPressed(0, 177) then
            CleanupPreviews()
            isActive = false
            
            -- Reset placement data
            placementData = {
                cars_exhibitor = {},
                car_testdrive = {},
                car_delivery = {},
                car_preview = {},
                npcs = {},
                markers = {}
            }
            
            -- Restore NUI focus
            SetNuiFocus(true, true)
            
            -- Notify UI
            SendNUIMessage({
                action = "individualLocationCancelled"
            })
            break
        end
        
        Wait(waitTime)
    end
end