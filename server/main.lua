-- Dealerships Server Script
-- Sistema de concesionarios de vehículos

local dealershipsCache = {}
local lastCacheUpdate = 0

-- Reduce vehicle stock when purchased
function reduceVehicleStock(dealershipId, vehicleModel, categoryName, callback)
    local dealershipData = MySQL.single.await("SELECT * FROM zyra_dealerships WHERE id = ?", {dealershipId})
    
    if not dealershipData or not dealershipData.stocks then
        if callback then
            callback(false)
        end
        return
    end
    
    local success, stocksData = pcall(json.decode, dealershipData.stocks)
    if not success or not stocksData then
        if callback then
            callback(false)
        end
        return
    end
    
    local category = stocksData[categoryName]
    if not category or not category.categoryStock then
        if callback then
            callback(false)
        end
        return
    end
    
    -- Find and reduce stock for the specific vehicle
    for stockIndex, vehicleStock in ipairs(category.categoryStock) do
        if vehicleStock.model == vehicleModel then
            if vehicleStock.stockEnabled and vehicleStock.stock and vehicleStock.stock > 0 then
                -- Reduce stock by 1
                stocksData[categoryName].categoryStock[stockIndex].stock = vehicleStock.stock - 1
                
                -- Update database
                local updateSuccess = MySQL.update.await(
                    "UPDATE zyra_dealerships SET stocks = ? WHERE id = ?",
                    {json.encode(stocksData), dealershipId}
                )
                
                if callback then
                    callback(updateSuccess)
                end
                return
            else
                -- Stock is 0 or stock tracking disabled
                if callback then
                    callback(false)
                end
                return
            end
        end
    end
    
    -- Vehicle not found in stock
    if callback then
        callback(false)
    end
end

-- Update dealerships cache from database
function updateDealershipsCache()
    local dealerships = MySQL.query.await("SELECT * FROM zyra_dealerships", {})
    dealershipsCache = {}
    
    if dealerships then
        for _, dealership in pairs(dealerships) do
            local markersData = {}
            local stocksData = {}
            local settingsData = {}
            local blipConfigData = {}
            
            -- Parse markers JSON
            if dealership.markers then
                local success, decoded = pcall(json.decode, dealership.markers)
                if success then
                    markersData = decoded
                end
            end
            
            -- Parse stocks JSON
            if dealership.stocks then
                local success, decoded = pcall(json.decode, dealership.stocks)
                if success then
                    stocksData = decoded
                end
            end
            
            -- Parse settings JSON
            if dealership.settings then
                local success, decoded = pcall(json.decode, dealership.settings)
                if success then
                    settingsData = decoded
                end
            end
            
            -- Parse blip config JSON
            if dealership.blipConfig then
                local success, decoded = pcall(json.decode, dealership.blipConfig)
                if success then
                    blipConfigData = decoded
                end
            end
            
            -- Store in cache
            dealershipsCache[dealership.id] = {
                id = dealership.id,
                name = dealership.label,
                markers = markersData,
                stocks = stocksData,
                settings = settingsData,
                blipConfig = blipConfigData
            }
        end
    end
    
    lastCacheUpdate = GetGameTimer()
    TriggerClientEvent("zyra_dealerships:receiveData", -1, dealershipsCache, lastCacheUpdate)
end

-- Handle initial data request from clients
RegisterNetEvent("zyra_dealerships:requestInitialData", function()
    local playerId = source
    
    -- Update cache if empty
    if not next(dealershipsCache) then
        updateDealershipsCache()
    end
    
    TriggerClientEvent("zyra_dealerships:receiveData", playerId, dealershipsCache, lastCacheUpdate)
end)

-- Save all dealerships (admin UI)
lib.callback.register("zyra_dealerships:ui:saveAll", function(playerId, data)
    local success, result = pcall(function()
        if not data or not data.data then
            return {
                success = false,
                error = "No data provided"
            }
        end
        
        local dealershipsToSave = data.data
        local savedCount = 0
        local errorCount = 0
        
        for _, dealership in pairs(dealershipsToSave) do
            if dealership.id and dealership.name then
                -- Prepare markers data
                local markersData = {
                    cars_exhibitor = dealership.cars_exhibitor or {},
                    markers = dealership.markers or {},
                    npcs = dealership.npcs or {},
                    car_testdrive = dealership.car_testdrive or {},
                    car_preview = dealership.car_preview or {},
                    car_delivery = dealership.car_delivery or {}
                }
                
                -- Prepare settings data with defaults
                local settingsData = {
                    allowTestDrive = true,
                    testDriveTime = 5
                }
                
                if dealership.settings then
                    if dealership.settings.allowTestDrive ~= nil then
                        settingsData.allowTestDrive = dealership.settings.allowTestDrive
                    end
                    if dealership.settings.testDriveTime ~= nil then
                        settingsData.testDriveTime = dealership.settings.testDriveTime
                    end
                end
                
                -- Prepare blip config with defaults
                local blipConfigData = {
                    sprite = 326,
                    color = 3,
                    scale = 0.8
                }
                
                if dealership.blipConfig then
                    if dealership.blipConfig.sprite ~= nil then
                        blipConfigData.sprite = tonumber(dealership.blipConfig.sprite) or 326
                    end
                    if dealership.blipConfig.color ~= nil then
                        blipConfigData.color = tonumber(dealership.blipConfig.color) or 3
                    end
                    if dealership.blipConfig.scale ~= nil then
                        blipConfigData.scale = tonumber(dealership.blipConfig.scale) or 0.8
                    end
                end
                
                -- Prepare record for database
                local dbRecord = {
                    id = dealership.id,
                    label = dealership.name,
                    markers = json.encode(markersData),
                    stocks = json.encode(dealership.stock or {}),
                    settings = json.encode(settingsData),
                    blipConfig = json.encode(blipConfigData)
                }
                
                -- Check if record exists
                local exists = MySQL.single.await("SELECT id FROM zyra_dealerships WHERE id = ?", {dealership.id})
                
                local saveSuccess = false
                if exists then
                    -- Update existing record
                    saveSuccess = MySQL.update.await(
                        "UPDATE zyra_dealerships SET label = ?, markers = ?, stocks = ?, settings = ?, blipConfig = ? WHERE id = ?",
                        {dbRecord.label, dbRecord.markers, dbRecord.stocks, dbRecord.settings, dbRecord.blipConfig, dbRecord.id}
                    )
                else
                    -- Insert new record
                    saveSuccess = MySQL.insert.await(
                        "INSERT INTO zyra_dealerships (id, label, markers, stocks, settings, blipConfig) VALUES (?, ?, ?, ?, ?, ?)",
                        {dbRecord.id, dbRecord.label, dbRecord.markers, dbRecord.stocks, dbRecord.settings, dbRecord.blipConfig}
                    )
                end
                
                if saveSuccess then
                    savedCount = savedCount + 1
                else
                    errorCount = errorCount + 1
                end
            else
                errorCount = errorCount + 1
            end
        end
        
        -- Update cache and notify clients if any saves succeeded
        if savedCount > 0 then
            updateDealershipsCache()
            TriggerClientEvent("zyra_dealerships:updateBlips", -1)
        end
        
        return {
            success = errorCount == 0,
            saved = savedCount,
            errors = errorCount
        }
    end)
    
    if not success then
        return {
            success = false,
            error = locale("errors.server_error"),
            saved = 0,
            errors = 1
        }
    end
    
    if not result then
        return {
            success = false,
            error = locale("errors.unknown_error"),
            saved = 0,
            errors = 1
        }
    end
    
    return result
end)

-- Get all dealerships for admin UI
lib.callback.register("zyra_dealerships:ui:getDealerships", function(playerId)
    if not Custom.isAdmin(playerId) then
        return false
    end
    
    local dealerships = MySQL.query.await("SELECT * FROM zyra_dealerships", {})
    
    if not dealerships then
        return {}
    end
    
    -- Helper function to extract coordinates from markers
    local function getCoordinates(markersData)
        if markersData.coords and markersData.coords.x and markersData.coords.y and markersData.coords.z then
            return markersData.coords
        elseif markersData.cars_exhibitor and #markersData.cars_exhibitor > 0 then
            return markersData.cars_exhibitor[1]
        elseif markersData.markers and #markersData.markers > 0 then
            return markersData.markers[1]
        end
        return {x = 0, y = 0}
    end
    
    local dealershipsList = {}
    
    for _, dealership in pairs(dealerships) do
        local markersData = {}
        local stocksData = {}
        local settingsData = {}
        
        -- Parse markers
        if dealership.markers then
            local success, decoded = pcall(json.decode, dealership.markers)
            if success then
                markersData = decoded
            else
                markersData = {}
            end
        end
        
        -- Parse stocks
        if dealership.stocks then
            local success, decoded = pcall(json.decode, dealership.stocks)
            if success then
                stocksData = decoded
            else
                stocksData = {}
            end
        end
        
        -- Parse settings with defaults
        if dealership.settings then
            local success, decoded = pcall(json.decode, dealership.settings)
            if success then
                settingsData = decoded
            else
                settingsData = {}
            end
        end
        
        -- Parse blip config with defaults
        local blipConfigData = {}
        if dealership.blipConfig then
            local success, decoded = pcall(json.decode, dealership.blipConfig)
            if success then
                blipConfigData = decoded
            else
                blipConfigData = {}
            end
        end
        
        if blipConfigData.sprite == nil then blipConfigData.sprite = 326 end
        if blipConfigData.color == nil then blipConfigData.color = 3 end
        if blipConfigData.scale == nil then blipConfigData.scale = 0.8 end
        
        if settingsData.allowTestDrive == nil then settingsData.allowTestDrive = true end
        if settingsData.testDriveTime == nil then settingsData.testDriveTime = 5 end
        
        -- Build dealership object
        local dealershipData = {
            id = dealership.id,
            name = dealership.label,
            cars_exhibitor = markersData.cars_exhibitor or {},
            markers = markersData.markers or {},
            car_testdrive = markersData.car_testdrive or {},
            car_delivery = markersData.car_delivery or {},
            car_preview = markersData.car_preview or {},
            npcs = markersData.npcs or {},
            coords = getCoordinates(markersData),
            stock = stocksData,
            settings = settingsData,
            blipConfig = blipConfigData
        }
        
        table.insert(dealershipsList, dealershipData)
    end
    
    return dealershipsList
end)

-- Delete dealership
lib.callback.register("zyra_dealerships:ui:deleteDealership", function(playerId, data)
    if not data or not data.dealership then
        return false
    end
    
    local success = MySQL.query.await("DELETE FROM zyra_dealerships WHERE id = ?", {data.dealership})
    
    if success then
        updateDealershipsCache()
    end
    
    return success
end)

-- Get dealerships data (for client sync)
lib.callback.register("zyra_dealerships:getDealershipsData", function(playerId, clientUpdateTime)
    -- Check if client needs full update
    if not clientUpdateTime or clientUpdateTime < lastCacheUpdate or not next(dealershipsCache) then
        -- Update cache if empty
        if not next(dealershipsCache) then
            updateDealershipsCache()
        end
        
        return {
            dealerships = dealershipsCache,
            updateTime = lastCacheUpdate,
            fullUpdate = true
        }
    end
    
    -- Client is up to date
    return {
        dealerships = {},
        updateTime = lastCacheUpdate,
        fullUpdate = false
    }
end)

-- Handle routing bucket for test drives
lib.callback.register("zyra_dealership:routingBucketHandler", function(playerId, bucketId)
    local targetBucket = bucketId or 0
    
    if not bucketId or not playerId then
        targetBucket = 0
    end
    
    SetPlayerRoutingBucket(playerId, targetBucket)
    return GetPlayerRoutingBucket(playerId)
end)

-- Purchase vehicle
lib.callback.register("zyra_dealerships:sv:purchaseVehicle", function(playerId, purchaseData)
    if not purchaseData or not purchaseData.dealershipId or not purchaseData.vehicleModel or not purchaseData.paymentMethod then
        return {
            success = false,
            error = locale("errors.incomplete_purchase_data")
        }
    end
    
    local playerPed = GetPlayerPed(playerId)
    if not playerPed or playerPed == 0 then
        return {
            success = false,
            error = locale("errors.invalid_player")
        }
    end
    
    local dealershipId = purchaseData.dealershipId
    local vehicleModel = purchaseData.vehicleModel
    local paymentMethod = purchaseData.paymentMethod
    
    -- Get dealership data
    local dealershipData = MySQL.single.await("SELECT * FROM zyra_dealerships WHERE id = ?", {dealershipId})
    
    if not dealershipData then
        return {
            success = false,
            error = locale("errors.dealership_not_found")
        }
    end
    
    -- Parse stocks
    local success, stocksData = pcall(json.decode, dealershipData.stocks)
    if not success or not stocksData then
        return {
            success = false,
            error = locale("errors.database")
        }
    end
    
    -- Find vehicle in stock
    local vehicleFound = false
    local vehicleData = nil
    local categoryName = nil
    
    for catName, category in pairs(stocksData) do
        if category.categoryStock then
            for _, vehicle in ipairs(category.categoryStock) do
                if vehicle.model == vehicleModel then
                    vehicleFound = true
                    vehicleData = vehicle
                    categoryName = catName
                    break
                end
            end
        end
        if vehicleFound then
            break
        end
    end
    
    if not vehicleFound then
        return {
            success = false,
            error = locale("errors.vehicle_not_found_dealership")
        }
    end
    
    -- Check if player can buy this category
    local canBuy = Custom.canBuyCategory(playerId, categoryName, vehicleModel)
    if not canBuy.cant then
        return {
            success = false,
            error = canBuy.msg
        }
    end
    
    -- Check if payment method is allowed
    local allowedMethods = vehicleData.paymentMethods or {}
    if not allowedMethods[paymentMethod] then
        return {
            success = false,
            error = locale("errors.payment_method_not_allowed")
        }
    end
    
    -- Get prices
    local prices = vehicleData.prices or {}
    local cashPrice = 0
    local xpPrice = 0
    
    if paymentMethod == "cash" then
        cashPrice = prices.cash or vehicleData.price or 0
    elseif paymentMethod == "bank" then
        cashPrice = prices.bank or vehicleData.price or 0
    elseif paymentMethod == "xp" then
        xpPrice = prices.xp or vehicleData.xp or 0
    else
        return {
            success = false,
            error = locale("errors.invalid_payment_method")
        }
    end
    
    -- Validate prices
    if paymentMethod ~= "xp" and cashPrice <= 0 then
        return {
            success = false,
            error = locale("errors.price_not_configured")
        }
    end
    
    if paymentMethod == "xp" and xpPrice <= 0 then
        return {
            success = false,
            error = locale("errors.xp_price_not_configured")
        }
    end
    
    -- Check stock availability
    if vehicleData.stockEnabled then
        local stock = vehicleData.stock or 0
        if stock <= 0 then
            return {
                success = false,
                error = locale("errors.vehicle_no_stock")
            }
        end
    end
    
    -- Log purchase attempt
    local playerName = GetPlayerName(playerId)
    local playerIdentifier = Custom.getPlayerIdentifier and Custom.getPlayerIdentifier(playerId) or "unknown"
    
    Debug.debug("[DEALERSHIP PURCHASE] Jugador: " .. playerName .. " (" .. playerIdentifier .. ")")
    Debug.debug("[DEALERSHIP PURCHASE] Vehículo: " .. vehicleModel .. " | Concesionario: " .. dealershipId)
    Debug.debug("[DEALERSHIP PURCHASE] Método: " .. paymentMethod .. " | Precio: " .. (cashPrice > 0 and "$" .. cashPrice or xpPrice .. " XP"))
    
    -- Process payment
    local paymentInfo = {
        method = paymentMethod,
        amount = paymentMethod == "xp" and xpPrice or cashPrice
    }
    
    local paymentSuccess = Custom.doPayment(playerId, paymentInfo)
    
    if not paymentSuccess then
        return {
            success = false,
            error = locale("errors.insufficient_money")
        }
    end
    
    Debug.debug("[DEALERSHIP PURCHASE] PAGO EXITOSO para: " .. playerName .. " (" .. vehicleModel .. ")")
    
    -- Reduce stock if enabled
    if vehicleData.stockEnabled then
        reduceVehicleStock(dealershipId, vehicleModel, categoryName, function(stockReduced)
            if stockReduced then
                Debug.debug("[DEALERSHIP PURCHASE] Stock reducido para: " .. vehicleModel)
                updateDealershipsCache()
            else
                Debug.debug("[DEALERSHIP PURCHASE] Error al reducir stock para: " .. vehicleModel)
            end
        end)
    end
    
    -- Generate plate
    local plate = Custom.GeneratePlate()
    
    return {
        success = true,
        plate = plate
    }
end)

-- Force cache update
lib.callback.register("zyra_dealerships:ui:forceUpdate", function(playerId, data)
    if data and data.autoUpdate then
        updateDealershipsCache()
        return true
    end
    
    if not Custom.isAdmin(playerId) then
        return false
    end
    
    updateDealershipsCache()
    return true
end)

-- Update individual location markers
lib.callback.register("zyra_dealerships:ui:updateIndividualLocation", function(playerId, data)
    if not data or not data.dealershipId or not data.locationType then
        return false
    end
    
    local dealershipId = data.dealershipId
    local locationType = data.locationType
    local locations = data.locations or {}
    
    -- Get current dealership data
    local dealershipData = MySQL.single.await("SELECT * FROM zyra_dealerships WHERE id = ?", {dealershipId})
    
    if not dealershipData then
        return true
    end
    
    -- Parse existing markers
    local markersData = {}
    if dealershipData.markers then
        local success, decoded = pcall(json.decode, dealershipData.markers)
        if success then
            markersData = decoded
        end
    end
    
    -- Update specific location type
    markersData[locationType] = locations
    
    -- Save to database
    local updateSuccess = MySQL.update.await(
        "UPDATE zyra_dealerships SET markers = ? WHERE id = ?",
        {json.encode(markersData), dealershipId}
    )
    
    if updateSuccess then
        updateDealershipsCache()
    end
    
    return updateSuccess
end)

-- Get debug info
lib.callback.register("zyra_dealerships:ui:getDebugInfo", function(playerId)
    local debugInfo = {
        cacheCount = table.count(dealershipsCache),
        lastUpdateTime = lastCacheUpdate,
        serverTime = GetGameTimer(),
        dealerships = {}
    }
    
    for dealershipId, dealership in pairs(dealershipsCache) do
        debugInfo.dealerships[dealershipId] = {
            id = dealershipId,
            name = dealership.name,
            hasMarkers = dealership.markers ~= nil,
            hasStocks = dealership.stocks ~= nil,
            markersCount = dealership.markers and table.count(dealership.markers) or 0,
            stocksCount = dealership.stocks and table.count(dealership.stocks) or 0
        }
    end
    
    return debugInfo
end)

-- Utility: Count table entries
function table.count(tbl)
    local count = 0
    for _ in pairs(tbl) do
        count = count + 1
    end
    return count
end

-- Get translations for client
lib.callback.register("zyra_dealerships:getTranslations", function(playerId)
    local language = Config.Language or "en"
    
    -- Load locale file
    local function loadLocaleFile(lang)
        local localeContent = LoadResourceFile(GetCurrentResourceName(), ("locales/%s.json"):format(lang))
        
        if not localeContent then
            localeContent = LoadResourceFile(GetCurrentResourceName(), "locales/en.json")
        end
        
        if not localeContent then
            Debug.error("Locale file not found for language: " .. lang)
        end
        
        return localeContent and json.decode(localeContent) or {}
    end
    
    -- Flatten nested translations
    local function flattenTranslations(translations, flat, prefix)
        for key, value in pairs(translations) do
            local fullKey = prefix and (prefix .. "." .. key) or key
            
            if type(value) == "table" then
                flattenTranslations(value, flat, fullKey)
            else
                flat[fullKey] = value
            end
        end
        return flat
    end
    
    local translations = loadLocaleFile(language)
    
    if not translations or not next(translations) then
        Debug.error("No translations found for language: " .. language)
        return {}
    end
    
    local flatTranslations = flattenTranslations(translations, {})
    
    Debug.debug("Translations loaded for language:", language, "Keys:", table.count(flatTranslations))
    
    return flatTranslations
end)

-- Initialize on MySQL ready
MySQL.ready(function()
    -- Wait for custom script to load
    while not loadScript do
        Wait(500)
    end
    
    -- Verify database structure
    local dealershipsDb = Database.new("zyra_dealerships")
    dealershipsDb:verifyDatabaseStructure()
    
    local financingDb = Database.new("zyra_dealerships_financing")
    financingDb:verifyDatabaseStructure()
    
    -- Load initial cache
    updateDealershipsCache()
end)

-- Add vehicle to database after purchase
lib.callback.register("zyra_dealerships:sv:addVehicleToDatabase", function(playerId, vehicleInfo)
    if not vehicleInfo or not vehicleInfo.vehicleModel or not vehicleInfo.plate then
        return {
            success = false,
            error = locale("errors.incomplete_data")
        }
    end
    
    local promise = promise.new()
    
    Custom.addVehicleToDatabase(
        playerId,
        vehicleInfo.vehicleModel,
        vehicleInfo.plate,
        vehicleInfo.props,
        function(success, message)
            if Config.Debug then
                print("^2[ZYRA DEALERSHIPS] ^7Resultado guardado en DB: " .. tostring(success) .. " - " .. (message or "Sin mensaje"))
            end
            
            promise:resolve({
                success = success,
                message = message or ""
            })
        end
    )
    
    return Citizen.Await(promise)
end)