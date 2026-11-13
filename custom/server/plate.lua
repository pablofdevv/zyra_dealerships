Custom.GeneratePlate = function()
    local attempts = 0
    local maxAttempts = 100
    
    while attempts < maxAttempts do
        local plate = ''
        
        for i = 1, 8 do
            if i <= 4 then
                plate = plate .. string.char(math.random(65, 90))
            else
                plate = plate .. math.random(0, 9)
            end
        end
        
        local exists = Custom.PlateExists(plate)
        if not exists then
            return plate
        end
        
        attempts = attempts + 1
    end
    
    return nil
end

Custom.PlateExists = function(plate)
    if Config.Framework == 'qb-core' then
        local result = MySQL.single.await('SELECT plate FROM player_vehicles WHERE plate = ?', {plate})
        return result ~= nil
    elseif Config.Framework == 'esx' then
        local result = MySQL.single.await('SELECT plate FROM owned_vehicles WHERE plate = ?', {plate})
        return result ~= nil
    elseif Config.Framework == 'qbx' then
        local result = MySQL.single.await('SELECT plate FROM player_vehicles WHERE plate = ?', {plate})
        return result ~= nil
    end
    
    return false
end