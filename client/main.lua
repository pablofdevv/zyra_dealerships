-- Vehicle list cache
local vehicleListCache = {}

-- Zyra Notify adapter
local function DealershipNotify(message, notifyType, duration)
    local text = message or 'Notificación'
    local notificationType = notifyType or 'info'
    local notificationDuration = duration or 4000

    local ok, err = pcall(function()
        exports['zyra_notify']:ShowNotification(
            text,
            notificationType,
            notificationDuration
        )
    end)

    if not ok then
        print(('[zyra-dealerships] Error de zyra_notify: %s'):format(tostring(err)))
    end
end

-- Global compatibility bridge
Custom = Custom or {}
Custom.Notify = DealershipNotify

-- Function to generate a list of all available vehicle models
function generateVehicleList()
    if next(vehicleListCache) then
        return vehicleListCache
    end

    local allVehicleModels = GetAllVehicleModels()

    for _, vehicleHash in pairs(allVehicleModels) do
        local modelHash = vehicleHash
        local displayName = GetDisplayNameFromVehicleModel(modelHash)

        table.insert(vehicleListCache, {
            model = modelHash,
            label = displayName
        })
    end

    return vehicleListCache
end

-- Register the /dealer command
RegisterCommand('dealer', function(source, args, rawCommand)
    lib.callback('zyra_dealerships:ui:getDealerships', false, function(dealerships)
        if dealerships == false then
            Custom.Notify(
                locale('notifications.no_admin_permissions'),
                'error'
            )
            return
        end

        SetNuiFocus(true, true)

        SendNUIMessage({
            action = 'openAdmin',
            dealerships = dealerships,
            vehicles = generateVehicleList()
        })
    end)
end, false)

-- NUI Callback: Close dealership menu
RegisterNUICallback('close', function(data, callback)
    SetNuiFocus(false, false)
    cleanupPreviewCamera()

    lib.callback.await(
        'zyra_dealership:routingBucketHandler',
        false
    )

    callback(true)
end)

-- NUI Callback: Get configuration
RegisterNUICallback('getConfig', function(data, callback)
    callback({
        FinancingConfig = Config.FinancingConfig
    })
end)

-- NUI Callback: Teleport player to coordinates
RegisterNUICallback('zyra_dealerships:ui:teleport', function(data, callback)
    DoScreenFadeOut(1000)

    while not IsScreenFadedOut() do
        Wait(0)
    end

    SetEntityCoords(
        cache.ped,
        data.coords.x,
        data.coords.y,
        data.coords.z,
        false,
        false,
        false,
        true
    )

    DoScreenFadeIn(2000)
    callback(true)
end)

-- NUI Callback: Spawn vehicle for testing
RegisterNUICallback('zyra_dealerships:ui:spawnVehicle', function(data, callback)
    local vehicleData = data.vehicle

    if not vehicleData or not vehicleData.model then
        DealershipNotify('Modelo de vehículo inválido', 'error')
        callback(false)
        return
    end

    local modelHash = GetHashKey(vehicleData.model)

    if not IsModelValid(modelHash) then
        DealershipNotify('El modelo de vehículo no es válido', 'error')
        callback(false)
        return
    end

    RequestModel(modelHash)

    DoScreenFadeOut(1000)

    if IsPedInAnyVehicle(cache.ped, false) then
        local currentVehicle = GetVehiclePedIsIn(cache.ped, false)

        if currentVehicle and currentVehicle ~= 0 then
            SetEntityAsMissionEntity(currentVehicle, true, true)
            DeleteVehicle(currentVehicle)
        end
    end

    while not IsModelInCdimage(modelHash) do
        Wait(0)
    end

    while not HasModelLoaded(modelHash) do
        Wait(0)
    end

    while not IsScreenFadedOut() do
        Wait(0)
    end

    DoScreenFadeIn(2000)

    local playerCoords = GetEntityCoords(cache.ped)
    local playerHeading = GetEntityHeading(cache.ped)

    local spawnedVehicle = CreateVehicle(
        modelHash,
        playerCoords.x,
        playerCoords.y,
        playerCoords.z,
        playerHeading,
        true,
        false
    )

    if not spawnedVehicle or spawnedVehicle == 0 then
        SetModelAsNoLongerNeeded(modelHash)
        DealershipNotify('No se pudo crear el vehículo', 'error')
        callback(false)
        return
    end

    SetVehicleOnGroundProperly(spawnedVehicle)
    SetEntityAsMissionEntity(spawnedVehicle, true, true)
    SetVehicleNumberPlateText(spawnedVehicle, 'DEALERSHIP')
    TaskWarpPedIntoVehicle(cache.ped, spawnedVehicle, -1)
    SetModelAsNoLongerNeeded(modelHash)

    callback(true)
end)

-- NUI Callback: Delete dealership
RegisterNUICallback('zyra_dealerships:ui:deleteDealership', function(data, callback)
    lib.callback(
        'zyra_dealerships:ui:deleteDealership',
        false,
        function(success)
            if success then
                Custom.Notify(
                    'Concesionario eliminado correctamente',
                    'success'
                )
            else
                Custom.Notify(
                    'No se pudo eliminar el concesionario',
                    'error'
                )
            end

            callback(success == true)
        end,
        data
    )
end)

-- NUI Callback: Save all dealership data
RegisterNUICallback('zyra_dealerships:ui:saveAll', function(data, callback)
    lib.callback(
        'zyra_dealerships:ui:saveAll',
        false,
        function(success)
            if success then
                Custom.Notify(
                    locale('notifications.saved_successfully'),
                    'success'
                )
            else
                Custom.Notify(
                    'No se pudieron guardar los cambios',
                    'error'
                )
            end

            callback(success == true)
        end,
        data
    )
end)

-- NUI Callback: Delete creator point
RegisterNUICallback('deleteCreatorPoint', function(data, callback)
    if data.type and data.index ~= nil then
        DeleteCreatorPoint(data.type, data.index)
    end

    callback(true)
end)

-- NUI Callback: Force update dealership data
RegisterNUICallback('zyra_dealerships:ui:forceUpdate', function(data, callback)
    lib.callback(
        'zyra_dealerships:ui:forceUpdate',
        false,
        function(success)
            if success then
                Custom.Notify(
                    locale('notifications.data_updated'),
                    'success'
                )
            else
                Custom.Notify(
                    locale('notifications.error_updating_data'),
                    'error'
                )
            end

            callback(success == true)
        end
    )
end)

-- NUI Callback: Setup individual location
RegisterNUICallback('setupIndividualLocation', function(data, callback)
    setupIndividualLocation(
        data.dealershipId,
        data.locationType,
        data.currentData,
        function(result)
            if not result then
                callback(false)
                return
            end

            lib.callback(
                'zyra_dealerships:ui:updateIndividualLocation',
                false,
                function(updateSuccess)
                    if updateSuccess then
                        Custom.Notify(
                            locale('notifications.locations_updated'),
                            'success'
                        )

                        lib.callback(
                            'zyra_dealerships:ui:getDealerships',
                            false,
                            function(dealerships)
                                SendNUIMessage({
                                    action = 'refreshDealerships',
                                    dealerships = dealerships
                                })
                            end
                        )
                    else
                        Custom.Notify(
                            locale('notifications.error_updating_locations'),
                            'error'
                        )
                    end

                    callback(updateSuccess == true)
                end,
                result
            )
        end
    )
end)

-- NUI Callback: Maintain NUI focus
RegisterNUICallback('maintainNuiFocus', function(data, callback)
    SetNuiFocus(true, true)
    callback(true)
end)

-- NUI Callback: Get translations
RegisterNUICallback('getTranslations', function(data, callback)
    local translations = lib.callback.await(
        'zyra_dealerships:getTranslations',
        false
    )

    callback(translations)
end)
