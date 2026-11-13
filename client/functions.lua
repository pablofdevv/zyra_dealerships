-- Performs a raycast from the gameplay camera in the direction it's facing
function RayCastGamePlayCamera(distance)
    local camRotation, camCoords, direction, targetCoords
    local shapeTestHandle
    local hit, hitCoords, surfaceNormal, materialHash, entityHit
    local retHit, retHitCoords, retEntityHit
    
    -- Get camera rotation and coordinates
    camRotation = GetGameplayCamRot()
    camCoords = GetGameplayCamCoord()
    
    -- Convert rotation to direction vector
    direction = RotationToDirection(camRotation)
    
    -- Calculate target coordinates by extending from camera position along direction
    targetCoords = {}
    targetCoords.x = camCoords.x + (direction.x * distance)
    targetCoords.y = camCoords.y + (direction.y * distance)
    targetCoords.z = camCoords.z + (direction.z * distance)
    
    -- Perform shape test ray
    shapeTestHandle = StartShapeTestRay(
        camCoords.x,
        camCoords.y,
        camCoords.z,
        targetCoords.x,
        targetCoords.y,
        targetCoords.z,
        -1,
        cache.ped,
        0
    )
    
    -- Get the results from the shape test
    hit, hitCoords, surfaceNormal, materialHash, entityHit = GetShapeTestResult(shapeTestHandle)
    
    -- Extract return values
    retHit = hitCoords
    retHitCoords = surfaceNormal
    retEntityHit = entityHit
    
    return retHit, retHitCoords, retEntityHit
end

-- Converts a rotation vector (in degrees) to a direction vector
function RotationToDirection(rotation)
    local rotationRadians, directionVector
    local degreesToRadians
    local sinZ, cosZ, sinX, cosX
    local absCosX
    
    -- Convert rotation from degrees to radians
    rotationRadians = {}
    degreesToRadians = math.pi / 180
    rotationRadians.x = degreesToRadians * rotation.x
    degreesToRadians = math.pi / 180
    rotationRadians.y = degreesToRadians * rotation.y
    degreesToRadians = math.pi / 180
    rotationRadians.z = degreesToRadians * rotation.z
    
    -- Calculate direction vector components
    directionVector = {}
    
    -- X component: -sin(z) * abs(cos(x))
    sinZ = math.sin(rotationRadians.z)
    sinZ = -sinZ
    cosX = math.cos(rotationRadians.x)
    absCosX = math.abs(cosX)
    directionVector.x = sinZ * absCosX
    
    -- Y component: cos(z) * abs(cos(x))
    cosZ = math.cos(rotationRadians.z)
    cosX = math.cos(rotationRadians.x)
    absCosX = math.abs(cosX)
    directionVector.y = cosZ * absCosX
    
    -- Z component: sin(x)
    sinX = math.sin(rotationRadians.x)
    directionVector.z = sinX
    
    return directionVector
end

-- Export functions
exports("RayCastGamePlayCamera", RayCastGamePlayCamera)
exports("RotationToDirection", RotationToDirection)