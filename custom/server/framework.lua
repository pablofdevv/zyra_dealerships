Custom.isAdmin = function(source)
    if not source then return false end
    
    local defaultAdminGroups = {
        ['qb-core'] = {'admin', 'god', 'superadmin'},
        ['esx'] = {'admin', 'superadmin', 'mod'},
        ['qbx'] = {'admin', 'god', 'superadmin'}
    }
    
    local adminGroups = Config.AdminGroups and Config.AdminGroups[Config.Framework] or defaultAdminGroups[Config.Framework]
    
    local function checkAdminStatus(player, framework)
        if framework == 'qb-core' then
            local permissions = Framework.Functions.GetPermission(source)
            for _, permission in ipairs(adminGroups) do
                if IsPlayerAceAllowed(source, permission) or IsPlayerAceAllowed(source, 'command') or permissions[permission] then
                    return true
                end
            end
        elseif framework == 'qbx' then
            local permissions = exports.qbx_core:GetPermission(source)
            for _, permission in ipairs(adminGroups) do
                if IsPlayerAceAllowed(source, permission) or IsPlayerAceAllowed(source, 'command') or permissions[permission] then
                    return true
                end
            end
        elseif framework == 'esx' then
            local playerGroup = player.getGroup()
            if playerGroup and table.contains(adminGroups, playerGroup) then
                return true
            end
            
            local permissions = player.getPermissions()
            if permissions then
                for _, permission in pairs(permissions) do
                    if table.contains(adminGroups, permission) then
                        return true
                    end
                end
            end
        end
        
        return false
    end
    
    local frameworkHandlers = {
        ['qb-core'] = function()
            local player = Framework.Functions.GetPlayer(source)
            if not player then 
                return false 
            end
            
            return checkAdminStatus(player, 'qb-core')
        end,
        ['esx'] = function()
            local player = Framework.GetPlayerFromId(source)
            if not player then return false end
            return checkAdminStatus(player, 'esx')
        end,
        ['qbx'] = function()
            local player = exports.qbx_core:GetPlayer(source)
            if not player then return false end
            return checkAdminStatus(player, 'qbx')
        end
    }
    
    local handler = frameworkHandlers[Config.Framework]
    if not handler then
        return false
    end
    
    return handler()
end

Custom.getPlayerIdentifier = function(source)
    local src = source

    if Config.Framework == 'qb-core' then 
        local Player = Framework.Functions.GetPlayer(source)
        if not Player then return end
        return Player.PlayerData.citizenid
    elseif Config.Framework == 'esx' then 
        local Player = Framework.GetPlayerFromId(source)
        if not Player then return end
        return Player.getIdentifier()
    elseif Config.Framework == 'qbx' then
        local Player = exports.qbx_core:GetPlayer(source)
        if not Player then return end
        return Player.PlayerData.citizenid
    end
end

Custom.GetIdentifier = function(source)
    return Custom.getPlayerIdentifier(source)
end

Custom.removeFinanceMoney = function(source, amount)
    if Config.Framework == 'qb-core' then
        local Player = Framework.Functions.GetPlayer(source)
        if not Player then return false end
        
        if Player.Functions.RemoveMoney('bank', amount, "vehicle-financing") then
            return true
        end
    elseif Config.Framework == 'esx' then
        local xPlayer = Framework.GetPlayerFromId(source)
        if not xPlayer then return false end
        
        if xPlayer.getAccount('bank').money >= amount then
            xPlayer.removeAccountMoney('bank', amount)
            return true
        end
    elseif Config.Framework == 'qbx' then
        local Player = Framework.Functions.GetPlayer(source)
        if not Player then return false end
        
        if Player.Functions.RemoveMoney('bank', amount, "vehicle-financing") then
            return true
        end
    end
    return false
end

Custom.doPayment = function(source, paymentData)
    local method = paymentData.method
    local amount = paymentData.amount
    
    if not source or not paymentData or not method or not amount then
        return false
    end
    
    if method == 'xp' then
        local player = Framework.Functions.GetPlayer(source)
        if not player then return false end
        if exports['zyra_xp']:RemoveXPFromLicense(player.PlayerData.license, amount) then
            return true
        end
        return false
    end
    
    local paymentHandlers = {
        ['qb-core'] = {
            cash = function(player)
                if player.Functions.RemoveMoney('cash', amount, "dealership-payment") then
                    return true
                end
                return false
            end,
            bank = function(player)
                return player.Functions.RemoveMoney('bank', amount, "dealership-payment")
            end
        },
        ['esx'] = {
            cash = function(player)
                if player.getMoney() >= amount then
                    player.removeMoney(amount)
                    return true
                end
                return false
            end,
            bank = function(player)
                if player.getAccount('bank').money >= amount then
                    player.removeAccountMoney('bank', amount)
                    return true
                end
                return false
            end
        },
        ['qbx'] = {
            cash = function(player)
                return player.Functions.RemoveMoney('cash', amount, "dealership-payment")
            end,
            bank = function(player)
                return player.Functions.RemoveMoney('bank', amount, "dealership-payment")
            end
        }
    }
    
    local frameworkHandlers = {
        ['qb-core'] = function()
            local player = Framework.Functions.GetPlayer(source)
            if not player then return false end
            
            local handler = paymentHandlers['qb-core'][method]
            return handler and handler(player) or false
        end,
        ['esx'] = function()
            local player = Framework.GetPlayerFromId(source)
            if not player then return false end
            
            local handler = paymentHandlers['esx'][method]
            return handler and handler(player) or false
        end,
        ['qbx'] = function()
            local player = exports.qbx_core:GetPlayer(source)
            if not player then return false end
            
            local handler = paymentHandlers['qbx'][method]
            return handler and handler(player) or false
        end
    }
    
    local frameworkHandler = frameworkHandlers[Config.Framework]
    return frameworkHandler and frameworkHandler() or false
end

Custom.GetPlayerSourceByIdentifier = function(identifier)
    if Config.Framework == 'qb-core' then
        local players = Framework.Functions.GetQBPlayers()
        for _, player in pairs(players) do
            if player.PlayerData.citizenid == identifier then
                return player.PlayerData.source
            end
        end
    elseif Config.Framework == 'esx' then
        local players = Framework.GetPlayers()
        for _, playerId in ipairs(players) do
            local xPlayer = Framework.GetPlayerFromId(playerId)
            if xPlayer and xPlayer.getIdentifier() == identifier then
                return playerId
            end
        end
    elseif Config.Framework == 'qbx' then
        local players = exports.qbx_core:GetQBPlayers()
        for _, player in pairs(players) do
            if player.PlayerData.citizenid == identifier then
                return player.PlayerData.source
            end
        end
    end
    return nil
end

Custom.addVehicleToDatabase = function(source, vehicleModel, plate, props, callback)
    if not source or not vehicleModel or not plate then
        if callback then callback(false, "Parámetros requeridos faltantes") end
        return
    end
    
    local defaultProps = {
        model = GetHashKey(vehicleModel),
        plate = plate,
        bodyHealth = 1000.0,
        engineHealth = 1000.0,
        fuelLevel = 100.0,
        dirtLevel = 0.0
    }
    
    local vehicleProps = props and type(props) == "table" and props or defaultProps
    local vehiclePropsJson = json.encode(vehicleProps)
    
    local frameworkHandlers = {
        ['esx'] = function()
            local player = Framework.GetPlayerFromId(source)
            if not player then
                if callback then callback(false, locale("errors.player_not_found")) end
                return
            end
            
            local insertQuery = [[
                INSERT INTO owned_vehicles (owner, plate, vehicle) 
                VALUES (?, ?, ?)
            ]]
            
            MySQL.insert(insertQuery, {
                player.getIdentifier(),
                plate,
                vehiclePropsJson
            }, function(insertId)
                if callback then
                    callback(insertId and true or false, insertId and locale("errors.vehicle_added_successfully") or locale("errors.failed_add_vehicle"))
                end
            end)
        end,
        
        ['qb-core'] = function()
            local player = Framework.Functions.GetPlayer(source)
            if not player then
                if callback then callback(false, locale("errors.player_not_found")) end
                return
            end
            
            local insertQuery = [[
                INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, state) 
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ]]
            
            MySQL.insert(insertQuery, {
                player.PlayerData.license,
                player.PlayerData.citizenid,
                vehicleModel,
                GetHashKey(vehicleModel),
                vehiclePropsJson,
                plate,
                Config.VehiclePurchase.defaultGarage or 'pillboxgarage',
                1
            }, function(insertId)
                if callback then
                    callback(insertId and true or false, insertId and locale("errors.vehicle_added_successfully") or locale("errors.failed_add_vehicle"))
                end
            end)
        end,
        
        ['qbx'] = function()
            local player = exports.qbx_core:GetPlayer(source)
            if not player then
                if callback then callback(false, locale("errors.player_not_found")) end
                return
            end
            
            local insertQuery = [[
                INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, state) 
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ]]
            
            MySQL.insert(insertQuery, {
                player.PlayerData.license,
                player.PlayerData.citizenid,
                vehicleModel,
                GetHashKey(vehicleModel),
                vehiclePropsJson,
                plate,
                Config.VehiclePurchase.defaultGarage or 'pillboxgarage',
                1
            }, function(insertId)
                if callback then
                    callback(insertId and true or false, insertId and locale("errors.vehicle_added_successfully") or locale("errors.failed_add_vehicle"))
                end
            end)
        end
    }
    
    local handler = frameworkHandlers[Config.Framework]
    if handler then
        handler()
    else
        if callback then callback(false, locale("errors.framework_not_supported")) end
    end
end

Custom.canBuyCategory = function(source, categoryKey, vehicleModel)
    if not source or not categoryKey then
        return {cant = false, msg = locale("errors.incomplete_data")}
    end
    return {cant = true, msg = ""}
end
