-- Dealerships Financing Module
-- Sistema de financiamiento de vehículos

Financing = {}

-- Get vehicle data from dealership cache
function Financing.getVehicleData(vehicleModel, dealershipId)
    local dealership = dealershipsCache[dealershipId]
    
    if not dealership or not dealership.stocks then
        return nil
    end
    
    -- Search through all categories for the vehicle
    for categoryName, category in pairs(dealership.stocks) do
        if category.categoryStock then
            for _, vehicle in pairs(category.categoryStock) do
                if vehicle.model == vehicleModel then
                    return vehicle
                end
            end
        end
    end
    
    return nil
end

-- Generate financing plan with interest calculations
function Financing.generateFinancingPlan(vehicleData, periods)
    local interestRate = Config.FinancingConfig.interestRate
    local originalPrice = vehicleData.price
    local numPeriods = tonumber(periods)
    
    -- Calculate total interest percentage
    local totalInterestPercentage = interestRate * numPeriods
    
    -- Calculate total price with interest
    local totalPriceWithInterest = originalPrice + (originalPrice * totalInterestPercentage / 100)
    
    -- Calculate monthly payment
    local monthlyPayment = math.floor(totalPriceWithInterest / numPeriods)
    
    return {
        originalPrice = originalPrice,
        totalInterestPercentage = totalInterestPercentage,
        totalPriceWithInterest = math.floor(totalPriceWithInterest),
        monthlyPayment = monthlyPayment,
        periods = numPeriods,
        timeUnit = Config.FinancingConfig.timeUnit
    }
end

-- Save financing plan to database
function Financing.saveFinancingPlan(playerIdentifier, dealershipId, vehicleInfo, plate, financingPlan)
    local timeUnit = Config.FinancingConfig.timeUnit
    local secondsPerPeriod = 0
    
    -- Calculate seconds per payment period
    if timeUnit == "days" then
        secondsPerPeriod = 86400
    elseif timeUnit == "weeks" then
        secondsPerPeriod = 604800
    elseif timeUnit == "months" then
        secondsPerPeriod = 2592000
    else
        secondsPerPeriod = 86400
    end
    
    -- Calculate next payment date
    local nextPaymentDate = os.date("%Y-%m-%d %H:%M:%S", os.time() + secondsPerPeriod)
    
    local query = [[
        INSERT INTO zyra_dealerships_financing 
        (playeridentifier, dealershipid, vehicle, plate, cuoteprice, cuotes, nextpaymentdate, status, createdat, updatedat) 
        VALUES (?, ?, ?, ?, ?, ?, ?, 'active', ?, ?)
    ]]
    
    local currentDateTime = os.date("%Y-%m-%d %H:%M:%S")
    
    MySQL.insert(query, {
        playerIdentifier,
        dealershipId,
        json.encode(vehicleInfo),
        plate,
        financingPlan.monthlyPayment,
        financingPlan.periods,
        nextPaymentDate,
        currentDateTime,
        currentDateTime
    })
end

-- Get all active financings for a player
function Financing.getPlayerFinancings(playerIdentifier)
    local query = "SELECT * FROM zyra_dealerships_financing WHERE playeridentifier = ? AND status = \"active\""
    return MySQL.query.await(query, {playerIdentifier})
end

-- Finance vehicle callback
lib.callback.register("zyra_dealerships:financing:financeVehicle", function(playerId, purchaseData)
    local dealershipId = purchaseData.dealershipId
    local vehicleModel = purchaseData.vehicle.model
    local periods = purchaseData.periods
    
    -- Get vehicle data from cache
    local vehicleData = Financing.getVehicleData(vehicleModel, dealershipId)
    
    if not vehicleData then
        return {
            success = false,
            message = "Vehículo no encontrado en el dealership especificado"
        }
    end
    
    -- Check if vehicle allows financing
    if not vehicleData.financing then
        return {
            success = false,
            message = "Este vehículo no permite financiamiento"
        }
    end
    
    -- Handle initial payment if required
    if Config.FinancingConfig.payInitialPercentage > 0 then
        local initialPayment = math.floor(vehicleData.price * Config.FinancingConfig.payInitialPercentage / 100)
        
        local paymentSuccess = Custom.removeFinanceMoney(playerId, initialPayment)
        
        if not paymentSuccess then
            return {
                success = false,
                message = "No tienes suficiente dinero para pagar el inicial"
            }
        end
        
        -- Reduce price by initial payment
        vehicleData.price = vehicleData.price - initialPayment
    end
    
    -- Check if player can finance the vehicle
    local canFinanceResult = Custom.canFinanceVehicle(playerId, vehicleModel, vehicleData.price, periods)
    
    if not canFinanceResult.success then
        return {
            success = false,
            message = canFinanceResult.message
        }
    end
    
    -- Generate financing plan
    local financingPlan = Financing.generateFinancingPlan(vehicleData, periods)
    
    -- Get player identifier
    local playerIdentifier = Custom.GetIdentifier(playerId)
    
    if not playerIdentifier then
        return {
            success = false,
            message = "Error al obtener identificador del jugador"
        }
    end
    
    -- Generate license plate
    local plate = Custom.GeneratePlate()
    
    -- Save financing plan to database
    local vehicleInfo = {
        model = vehicleModel,
        label = vehicleData.label,
        originalPrice = vehicleData.price
    }
    
    Financing.saveFinancingPlan(playerIdentifier, dealershipId, vehicleInfo, plate, financingPlan)
    
    -- Trigger client event to finish payment process
    TriggerClientEvent("zyra_dealerships:financing:finishingPayment", playerId, {
        dealershipId = dealershipId,
        model = vehicleModel,
        plate = plate,
        firstColor = purchaseData.firstColor,
        secondaryColor = purchaseData.secondaryColor
    })
    
    return {
        success = true,
        message = "Vehículo financiado exitosamente"
    }
end)

-- Check pending payments (cron job)
function Financing.checkPendingPayments()
    Debug.debug("[FINANCING] Iniciando verificación de pagos pendientes")
    
    local currentTime = os.time()
    
    local query = [[
        SELECT * FROM zyra_dealerships_financing 
        WHERE status = 'active' 
        AND nextpaymentdate <= ?
    ]]
    
    local currentDateTime = os.date("%Y-%m-%d %H:%M:%S", currentTime)
    local pendingPayments = MySQL.query.await(query, {currentDateTime})
    
    if not pendingPayments then
        Debug.debug("[FINANCING] No se encontraron pagos pendientes")
        return
    end
    
    Debug.debug("[FINANCING] Pagos pendientes encontrados:", #pendingPayments)
    
    for _, financing in ipairs(pendingPayments) do
        Debug.debug("[FINANCING] Procesando pago para vehículo con placa:", financing.plate)
        
        -- Get player source from identifier
        local playerId = Custom.GetPlayerSourceByIdentifier(financing.playeridentifier)
        
        if playerId then
            Debug.debug("[FINANCING] Jugador encontrado (source):", playerId)
            
            -- Attempt to charge the player
            local paymentSuccess = Custom.removeFinanceMoney(playerId, financing.cuoteprice)
            
            if paymentSuccess then
                Debug.debug("[FINANCING] Pago exitoso - Monto:", financing.cuoteprice)
                
                -- Calculate next payment date
                local timeUnit = Config.FinancingConfig.timeUnit
                local secondsPerPeriod = 0
                
                if timeUnit == "days" then
                    secondsPerPeriod = 86400
                elseif timeUnit == "weeks" then
                    secondsPerPeriod = 604800
                elseif timeUnit == "months" then
                    secondsPerPeriod = 2592000
                end
                
                local nextPaymentDate = os.date("%Y-%m-%d %H:%M:%S", currentTime + secondsPerPeriod)
                local remainingPayments = financing.cuotes - 1
                
                if remainingPayments <= 0 then
                    -- Financing completed
                    Debug.debug("[FINANCING] Financiamiento completado para vehículo:", financing.plate)
                    
                    MySQL.update(
                        "UPDATE zyra_dealerships_financing SET status = \"completed\", updatedat = ? WHERE id = ?",
                        {currentDateTime, financing.id}
                    )
                    
                    TriggerClientEvent("zyra_dealerships:financing:paymentCompleted", playerId, {
                        plate = financing.plate,
                        message = "¡Felicidades! Has completado el pago de tu vehículo."
                    })
                else
                    -- Update next payment
                    Debug.debug("[FINANCING] Actualizando siguiente pago - Cuotas restantes:", remainingPayments)
                    
                    MySQL.update([[
                        UPDATE zyra_dealerships_financing 
                        SET cuotes = ?, nextpaymentdate = ?, updatedat = ?, delayed_payments = 0 
                        WHERE id = ?
                    ]], {remainingPayments, nextPaymentDate, currentDateTime, financing.id})
                    
                    TriggerClientEvent("zyra_dealerships:financing:paymentProcessed", playerId, {
                        plate = financing.plate,
                        amount = financing.cuoteprice,
                        remainingPayments = remainingPayments,
                        nextPaymentDate = nextPaymentDate
                    })
                end
            else
                -- Payment failed
                Debug.debug("[FINANCING] Pago fallido - Jugador sin fondos suficientes:", playerId)
                
                local delayedPayments = (financing.delayed_payments or 0) + 1
                
                if delayedPayments >= Config.FinancingConfig.maxDelayedPayments then
                    -- Max delayed payments reached
                    Debug.debug("[FINANCING] Máximo de cuotas retrasadas alcanzado - Vehículo:", financing.plate)
                    
                    TriggerEvent("zyra_dealerships:financing:maxDelayedPaymentsReached", {
                        playerIdentifier = financing.playeridentifier,
                        plate = financing.plate,
                        vehicle = json.decode(financing.vehicle)
                    })
                else
                    -- Increment delayed payments counter
                    Debug.debug("[FINANCING] Incrementando contador de cuotas retrasadas:", delayedPayments)
                    
                    MySQL.update([[
                        UPDATE zyra_dealerships_financing 
                        SET delayed_payments = ?, updatedat = ? 
                        WHERE id = ?
                    ]], {delayedPayments, currentDateTime, financing.id})
                end
                
                TriggerClientEvent("zyra_dealerships:financing:paymentFailed", playerId, {
                    plate = financing.plate,
                    amount = financing.cuoteprice,
                    message = locale("errors.financing_payment_failed"),
                    delayedPayments = delayedPayments,
                    maxDelayedPayments = Config.FinancingConfig.maxDelayedPayments
                })
            end
        else
            Debug.debug("[FINANCING] Jugador no encontrado para el pago:", financing.playeridentifier)
        end
    end
    
    Debug.debug("[FINANCING] Verificación de pagos completada")
end

-- Setup cron job for automatic payment checking
lib.cron.new(Config.FinancingConfig.cronExpression, function()
    Debug.debug("[FINANCING] Ejecutando tarea cron de verificación de pagos")
    Financing.checkPendingPayments()
end)

-- Get financing status for a specific vehicle
function Financing.getFinancingStatus(playerIdentifier, plate)
    Debug.debug("[FINANCING] Consultando estado de financiamiento - Placa:", plate)
    
    local query = [[
        SELECT * FROM zyra_dealerships_financing 
        WHERE playeridentifier = ? AND plate = ? AND status = 'active'
    ]]
    
    return MySQL.query.await(query, {playerIdentifier, plate})
end

-- Manual payment for financing
function Financing.payManualPayment(playerId, plate)
    Debug.debug("[FINANCING] Iniciando pago manual - Source:", playerId, "Placa:", plate)
    
    -- Get player identifier
    local playerIdentifier = Custom.GetIdentifier(playerId)
    
    if not playerIdentifier then
        Debug.debug("[FINANCING] Error: No se pudo obtener el identificador del jugador")
        return false
    end
    
    -- Get financing status
    local financingRecords = Financing.getFinancingStatus(playerIdentifier, plate)
    
    if not financingRecords or #financingRecords == 0 then
        Debug.debug("[FINANCING] Error: No se encontró financiamiento activo")
        return false
    end
    
    local financing = financingRecords[1]
    
    Debug.debug("[FINANCING] Financiamiento encontrado - Cuotas restantes:", financing.cuotes)
    
    -- Attempt payment
    local paymentSuccess = Custom.removeFinanceMoney(playerId, financing.cuoteprice)
    
    if paymentSuccess then
        Debug.debug("[FINANCING] Pago manual exitoso - Monto:", financing.cuoteprice)
        
        local currentTime = os.time()
        local currentDateTime = os.date("%Y-%m-%d %H:%M:%S", currentTime)
        
        -- Calculate next payment date
        local timeUnit = Config.FinancingConfig.timeUnit
        local secondsPerPeriod = 0
        
        if timeUnit == "days" then
            secondsPerPeriod = 86400
        elseif timeUnit == "weeks" then
            secondsPerPeriod = 604800
        elseif timeUnit == "months" then
            secondsPerPeriod = 2592000
        end
        
        local nextPaymentDate = os.date("%Y-%m-%d %H:%M:%S", currentTime + secondsPerPeriod)
        local remainingPayments = financing.cuotes - 1
        
        if remainingPayments <= 0 then
            -- Financing completed
            Debug.debug("[FINANCING] Financiamiento completado por pago manual")
            
            MySQL.update(
                "UPDATE zyra_dealerships_financing SET status = \"completed\", updatedat = ? WHERE id = ?",
                {currentDateTime, financing.id}
            )
            
            TriggerClientEvent("zyra_dealerships:financing:paymentCompleted", playerId, {
                plate = plate,
                message = locale("errors.financing_completed")
            })
        else
            -- Update financing record
            Debug.debug("[FINANCING] Actualizando financiamiento - Cuotas restantes:", remainingPayments)
            
            MySQL.update([[
                UPDATE zyra_dealerships_financing 
                SET cuotes = ?, nextpaymentdate = ?, updatedat = ? 
                WHERE id = ?
            ]], {remainingPayments, nextPaymentDate, currentDateTime, financing.id})
            
            TriggerClientEvent("zyra_dealerships:financing:paymentProcessed", playerId, {
                plate = plate,
                amount = financing.cuoteprice,
                remainingPayments = remainingPayments,
                nextPaymentDate = nextPaymentDate
            })
        end
        
        return true
    end
    
    Debug.debug("[FINANCING] Error: Pago manual fallido - Fondos insuficientes")
    return false
end

-- Register manual payment callback
lib.callback.register("zyra_dealerships:financing:payManualPayment", function(playerId, plate)
    return Financing.payManualPayment(playerId, plate)
end)