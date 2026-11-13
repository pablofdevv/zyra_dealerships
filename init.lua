-- FiveM Dealership System - Initialization Script
-- This script handles framework detection, version checking, translation loading, and configuration setup

-- Initialize global objects
Custom = {}
Framework = {}
Config = {
    Translations = {}  -- Initialize translations table to prevent nil errors
}
Internal = {}

-- Initialize Debug object with debug and error functions
Debug = {
    debug = function(...)
        if Config.Debug then
            print("^3[DEBUG]^0", ...)
        end
    end,
    error = function(...)
        print("^1[ERROR]^0", ...)
    end
}

-- Detect if running on server or client
local isServer = IsDuplicityVersion()

-- Get resource information
local resourceName = GetCurrentResourceName()
local resourceVersion = GetResourceMetadata(resourceName, "version", 0) or "1.0.0"

-- Framework detection configuration
local frameworkDetection = {
    framework = {
        "qbx_core",
        "qb-core",
        "es_extended"
    }
}

-- Check if a resource is started/running
local function isResourceStarted(resourceName)
    local state = GetResourceState(resourceName)
    return state == "started" or state == "starting"
end

-- Find the first started resource from a list
local function findStartedResource(resourceList)
    for _, resourceName in ipairs(resourceList) do
        if isResourceStarted(resourceName) then
            return resourceName
        end
    end
    return nil
end

-- Detect active frameworks
local activeFrameworks = {}
for frameworkType, resourceList in pairs(frameworkDetection) do
    activeFrameworks[frameworkType] = findStartedResource(resourceList)
end

-- Normalize framework name
local frameworkName
if activeFrameworks.framework == "es_extended" then
    frameworkName = "esx"
elseif activeFrameworks.framework == "qb-core" then
    frameworkName = "qb-core"
elseif activeFrameworks.framework == "qbx_core" then
    frameworkName = "qbx"
else
    frameworkName = activeFrameworks.framework
end

-- Set framework in config
activeFrameworks.framework = frameworkName
Config.Framework = activeFrameworks.framework

-- Get framework core object
local function getFrameworkObject()
    if Config.Framework == "esx" then
        return exports.es_extended:getSharedObject()
    elseif Config.Framework == "qb-core" then
        return exports["qb-core"]:GetCoreObject()
    elseif Config.Framework == "qbx_core" then
        return exports["qb-core"]:GetCoreObject()
    end
    return nil
end

-- Add utility function to table
table.contains = function(tbl, value)
    for _, item in pairs(tbl) do
        if item == value then
            return true
        end
    end
    return false
end

-- Server-side initialization
if isServer then
    -- Get framework object
    Framework = getFrameworkObject()
    
    -- Version check function
    local function checkVersion()
        local updateAvailable = false
        
        -- Check for updates from GitHub
        PerformHttpRequest(
            "https://raw.githubusercontent.com/ZyraCompanyES/ScriptsVersions/master/" .. resourceName .. ".txt",
            function(statusCode, responseBody, headers)
                -- If request failed, show startup message without version check
                if not responseBody then
                    if Config.Debug then
                        CreateThread(function()
                            print("^3========================================================^0")
                            print("^3[" .. resourceName .. "]^0")
                            print("* Framework: ^3" .. (activeFrameworks.framework or "Unknown") .. "^0")
                            print("* Language: ^3" .. (Config.Language or "Loading...") .. "^0")
                            print("* Debug: " .. (Config.Debug and "^2Enabled" or "^1Disabled") .. "^0")
                            print("* Version: ^3" .. resourceVersion .. "^0 Can't get version info!")
                            print("^3========================================================^0")
                        end)
                    end
                    loadScript = true
                    return
                end
                
                -- Try to decode JSON response
                local versionData = json.decode(responseBody)
                
                if not versionData or not versionData.version then
                    if Config.Debug then
                        CreateThread(function()
                            print("^3========================================================^0")
                            print("^3[" .. resourceName .. "]^0")
                            print("* Framework: ^3" .. (activeFrameworks.framework or "Unknown") .. "^0")
                            print("* Language: ^3" .. (Config.Language or "Loading...") .. "^0")
                            print("* Debug: " .. (Config.Debug and "^2Enabled" or "^1Disabled") .. "^0")
                            print("* Version: ^3" .. resourceVersion .. "^0 Can't get version info!")
                            print("^3========================================================^0")
                        end)
                    end
                    loadScript = true
                    return
                end
                
                -- Parse versions as numbers for comparison
                local latestVersionNum = tonumber(versionData.version:gsub("%.", ""))
                local currentVersionNum = tonumber(resourceVersion:gsub("%.", ""))
                
                if latestVersionNum > currentVersionNum then
                    updateAvailable = true
                end
                
                if Config.Debug then
                    CreateThread(function()
                        print("^3========================================================^0")
                        print("^3[" .. resourceName .. "]^0")
                        print("* Framework: ^3" .. (activeFrameworks.framework or "Unknown") .. "^0")
                        print("* Language: ^3" .. (Config.Language or "Loading...") .. "^0")
                        print("* Debug: " .. (Config.Debug and "^2Enabled" or "^1Disabled") .. "^0")
                        
                        if updateAvailable then
                            print("* Current Version: ^1" .. resourceVersion .. "^0")
                            print("* Latest Version: ^2" .. versionData.version .. "^0")
                            print("^1[UPDATE AVAILABLE] Please update to the latest version^0")
                        else
                            print("* Version: ^2" .. resourceVersion .. "^0")
                            print("^2[UP TO DATE] You are running the latest version^0")
                        end
                        
                        print("^3========================================================^0")
                    end)
                end
                
                loadScript = true
            end,
            "GET"
        )
    end
    
    -- Perform version check
    checkVersion()
end

-- Load locale file and flatten to dot notation
local function loadLocaleFile(language)
    local localeFile = LoadResourceFile(
        GetCurrentResourceName(),
        string.format("locales/%s.json", language)
    )
    
    -- Fallback to English if locale not found
    if not localeFile then
        localeFile = LoadResourceFile(
            GetCurrentResourceName(),
            "locales/en.json"
        )
    end
    
    if not localeFile then
        return {}
    end
    
    local decoded = json.decode(localeFile)
    return decoded or {}
end

-- Recursively flatten nested table to dot notation
local function flattenTable(source, target, prefix)
    for key, value in pairs(source) do
        local newKey = prefix and (prefix .. "." .. key) or key
        
        if type(value) == "table" then
            flattenTable(value, target, newKey)
        else
            target[newKey] = value
        end
    end
    return target
end

-- Locale function for translation
function locale(key, ...)
    local translation = Config.Translations[key]
    
    if translation then
        local args = {...}
        if args[1] then
            return translation:format(...)
        end
        return translation
    end
    
    return key
end

-- Count table entries
local function tableCount(tbl)
    if not tbl or type(tbl) ~= "table" then
        return 0
    end
    
    local count = 0
    for _ in pairs(tbl) do
        count = count + 1
    end
    return count
end

-- Load and process translations
CreateThread(function()
    -- Wait for language to be configured
    while not Config.Language do
        Wait(1000)
    end
    
    -- Load locale file
    local localeData = loadLocaleFile(Config.Language)
    
    -- Flatten translations and process template variables
    local flatTranslations = flattenTable(localeData, {})
    
    for key, value in pairs(flatTranslations) do
        if type(value) == "string" then
            -- Replace template variables like ${variable}
            for templateVar in value:gmatch("${[%w%s%p]-}") do
                local varName = templateVar:sub(3, -2)  -- Extract variable name
                local replacement = flatTranslations[varName]
                
                if replacement then
                    -- Escape % characters for gsub
                    replacement = replacement:gsub("%%", "%%%%")
                    value = value:gsub(templateVar, replacement)
                end
            end
        end
        
        Config.Translations[key] = value
    end
end)

-- Client-side translation callback
if not isServer then
    local translationCache = {}
    
    lib.callback.register("zyra_dealerships:getTranslations", function()
        local language = Config.Language or "en"
        
        -- Return cached translations if available
        if translationCache[language] then
            return translationCache[language]
        end
        
        -- Load locale file
        local localeData = loadLocaleFile(language)
        
        if not localeData or not next(localeData) then
            Debug.error("No translations found for language: " .. language)
            return {}
        end
        
        -- Flatten translations
        local flatTranslations = flattenTable(localeData, {})
        
        -- Cache for future use
        translationCache[language] = flatTranslations
        
        Debug.debug("Translations loaded and cached for language:", language, "Keys:", tableCount(flatTranslations))
        
        return flatTranslations
    end)
end