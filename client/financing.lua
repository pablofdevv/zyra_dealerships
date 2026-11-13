-- Zyra Dealerships - Vehicle Financing System
-- Handles vehicle financing/leasing functionality

-- ============================================================================
-- NUI CALLBACK - FINANCE VEHICLE
-- ============================================================================

-- Handle financing request from UI
RegisterNUICallback("financing:financeVehicle", function(financingData, callback)
    -- Request financing approval from server
    local result = lib.callback.await(
        "zyra_dealerships:financing:financeVehicle",
        false,
        financingData
    )
    
    -- Return result to UI
    callback(result)
end)

-- ============================================================================
-- SERVER EVENT - FINISH PAYMENT
-- ============================================================================

-- Handle completion of financing payment and vehicle delivery
RegisterNetEvent("zyra_dealerships:financing:finishingPayment", function(vehicleData)
    local dealershipId = vehicleData.dealershipId
    local dealershipInfo = dealershipsData[dealershipId]
    
    -- Verify dealership exists
    if not dealershipInfo then
        return
    end
    
    -- Get delivery location
    local deliveryMarker = dealershipInfo.markers.car_delivery[1]
    
    -- Fade out screen
    DoScreenFadeOut(500)
    Wait(500)
    
    -- Notify player of successful financing
    Custom.Notify(
        locale("notifications.vehicle_financed"),
        "success"
    )
    
    -- Load vehicle model
    local modelHash = GetHashKey(vehicleData.model)
    
    RequestModel(modelHash)
    local loadTimeout = 0
    while not HasModelLoaded(modelHash) and loadTimeout < 50 do
        Wait(100)
        loadTimeout = loadTimeout + 1
    end
    
    -- Check if model loaded successfully
    if not HasModelLoaded(modelHash) then
        Custom.Notify(
            locale("notifications.error_loading_vehicle"),
            "error"
        )
        return
    end
    
    local financedVehicle = nil
    
    -- Spawn vehicle if configured
    if Config.VehiclePurchase.spawnVehicle then
        -- Create the financed vehicle
        financedVehicle = CreateVehicle(
            modelHash,
            deliveryMarker.x,
            deliveryMarker.y,
            deliveryMarker.z,
            deliveryMarker.heading,
            true,
            false
        )
        
        -- Verify vehicle was created
        if not DoesEntityExist(financedVehicle) then
            Custom.Notify(
                locale("notifications.error_creating_vehicle"),
                "error"
            )
            return
        end
        
        -- Configure spawned vehicle
        SetModelAsNoLongerNeeded(modelHash)
        SetVehicleOnGroundProperly(financedVehicle)
        SetVehicleNumberPlateText(financedVehicle, vehicleData.plate)
        
        -- Apply custom colors
        SetVehicleCustomPrimaryColour(
            financedVehicle,
            vehicleColors.primary.r,
            vehicleColors.primary.g,
            vehicleColors.primary.b
        )
        
        SetVehicleCustomSecondaryColour(
            financedVehicle,
            vehicleColors.secondary.r,
            vehicleColors.secondary.g,
            vehicleColors.secondary.b
        )
        
        -- Set vehicle properties
        SetEntityAsMissionEntity(financedVehicle, true, true)
        TaskWarpPedIntoVehicle(cache.ped, financedVehicle, -1)
        SetVehicleEngineOn(financedVehicle, true, true, false)
        SetVehicleUndriveable(financedVehicle, false)
        SetVehicleDirtLevel(financedVehicle, 0.0)
        
        Wait(200)
        
        -- Get vehicle properties for database
        local vehicleProps = Custom.GetVehicleProps(financedVehicle)
        
        -- Save to database
        local dbResult = lib.callback.await(
            "zyra_dealerships:sv:addVehicleToDatabase",
            false,
            {
                vehicleModel = vehicleData.model,
                plate = vehicleData.plate,
                props = vehicleProps
            }
        )
        
        -- Debug logging
        if Config.Debug then
            print(
                "^2[ZYRA DEALERSHIPS] ^7Resultado DB financiamiento:",
                json.encode(dbResult)
            )
        end
        
        -- Give keys if configured
        if Config.VehiclePurchase.giveKeysOnPurchase then
            Custom.GiveKeys(financedVehicle, vehicleData.plate)
        end
    else
        -- Don't spawn vehicle, just save to database
        SetModelAsNoLongerNeeded(modelHash)
        
        -- Create basic vehicle properties
        local vehicleProps = {
            model = GetHashKey(vehicleData.model),
            plate = vehicleData.plate,
            bodyHealth = 1000.0,
            engineHealth = 1000.0,
            fuelLevel = 100.0,
            dirtLevel = 0.0,
            color1 = vehicleData.firstColor,
            color2 = vehicleData.secondaryColor
        }
        
        -- Save to database
        local dbResult = lib.callback.await(
            "zyra_dealerships:sv:addVehicleToDatabase",
            false,
            {
                vehicleModel = vehicleData.model,
                plate = vehicleData.plate,
                props = vehicleProps
            }
        )
        
        -- Debug logging
        if Config.Debug then
            print(
                "^2[ZYRA DEALERSHIPS] ^7Resultado DB financiamiento:",
                json.encode(dbResult)
            )
        end
    end
    
    -- Fade back in
    DoScreenFadeIn(2000)
    
    -- Close UI
    SetNuiFocus(false, false)
    
    -- Clean up preview camera
    cleanupPreviewCamera()
    
    -- Reset routing bucket
    lib.callback.await("zyra_dealership:routingBucketHandler", false)
end)