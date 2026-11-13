-- Database Management Class
-- Handles database table structure verification, creation, and updates

-- ============================================================================
-- DATABASE CLASS DEFINITION
-- ============================================================================

Database = {}
Database.__index = Database

-- ============================================================================
-- CONSTRUCTOR
-- ============================================================================

-- Create a new Database instance for a specific table
-- @param tableName: The name of the database table to manage
-- @return: A new Database instance
function Database.new(tableName)
    local instance = setmetatable({}, Database)
    instance.tableName = tableName
    return instance
end

-- ============================================================================
-- FILE OPERATIONS
-- ============================================================================

-- Read the SQL file containing database schema
-- @return: Contents of database.sql as a string, or nil if failed
function Database.readSQLFile()
    local resourcePath = GetResourcePath(GetCurrentResourceName())
    local sqlFilePath = resourcePath .. "/database.sql"
    
    local file = io.open(sqlFilePath, "r")
    if not file then
        Debug.debug("[DATABASE] Unable to read database.sql file")
        return nil
    end
    
    local fileContent = file:read("*a")
    file:close()
    
    return fileContent
end

-- ============================================================================
-- COLUMN INSPECTION
-- ============================================================================

-- Get information about all columns in the specified table
-- @param tableName: The name of the table to inspect
-- @return: Table with column information indexed by column name
function Database:getTableColumns(tableName)
    local columnInfo = MySQL.query.await("SHOW COLUMNS FROM ??", {tableName})
    local columns = {}
    
    for index, column in ipairs(columnInfo) do
        local columnName = column.Field
        local columnData = {
            exists = true,
            type = column.Type:upper(),
            null = column.Null,
            default = column.Default,
            position = index
        }
        columns[columnName] = columnData
    end
    
    return columns
end

-- ============================================================================
-- SQL PARSING FUNCTIONS
-- ============================================================================

-- Parse CREATE TABLE statement from SQL file
-- @param sqlContent: Full SQL file content
-- @return: Table with parsed column definitions
function Database:parseCreateTable(sqlContent)
    local parsedColumns = {}
    
    -- Find the CREATE TABLE statement for this specific table
    -- First, let's find the entire CREATE TABLE block
    local searchPattern = "CREATE%s+TABLE[^;]+`?" .. self.tableName .. "`?[^;]*;"
    local fullStatement = sqlContent:match(searchPattern)
    
    if not fullStatement then
        -- Try without semicolon
        searchPattern = "CREATE%s+TABLE[^%(]+`?" .. self.tableName .. "`?%s*%b()"
        fullStatement = sqlContent:match(searchPattern)
    end
    
    if not fullStatement then
        Debug.debug("[DATABASE] No CREATE TABLE statement found for " .. self.tableName)
        return parsedColumns
    end
    
    -- Extract just the content between parentheses
    local tableContent = fullStatement:match("%b()")
    if not tableContent then
        Debug.debug("[DATABASE] Could not extract table definition for " .. self.tableName)
        return parsedColumns
    end
    
    -- Remove outer parentheses
    tableContent = tableContent:sub(2, -2)
    
    local columnPosition = 1
    
    -- Split by commas that are not inside parentheses
    local function splitTableDefinition(content)
        local parts = {}
        local currentPart = ""
        local parenDepth = 0
        
        for i = 1, #content do
            local char = content:sub(i, i)
            
            if char == "(" then
                parenDepth = parenDepth + 1
                currentPart = currentPart .. char
            elseif char == ")" then
                parenDepth = parenDepth - 1
                currentPart = currentPart .. char
            elseif char == "," and parenDepth == 0 then
                if currentPart:match("%S") then
                    table.insert(parts, currentPart)
                end
                currentPart = ""
            else
                currentPart = currentPart .. char
            end
        end
        
        -- Add the last part
        if currentPart:match("%S") then
            table.insert(parts, currentPart)
        end
        
        return parts
    end
    
    local parts = splitTableDefinition(tableContent)
    
    -- Process each part
    for _, part in ipairs(parts) do
        -- Clean up the part
        local cleanPart = part:gsub("^%s+", ""):gsub("%s+$", "")
        cleanPart = cleanPart:gsub("`", "")
        
        -- Skip constraint definitions
        local isConstraint = cleanPart:match("^PRIMARY%s+KEY") or
                            cleanPart:match("^UNIQUE%s+KEY") or
                            cleanPart:match("^KEY%s+") or
                            cleanPart:match("^CONSTRAINT%s+") or
                            cleanPart:match("^FOREIGN%s+KEY") or
                            cleanPart:match("^INDEX%s+")
        
        if not isConstraint and cleanPart ~= "" then
            -- Extract column name (first word)
            local columnName = cleanPart:match("^([%w_]+)")
            
            if columnName then
                -- Get everything after the column name as the definition
                local afterName = cleanPart:match("^[%w_]+%s+(.+)$")
                
                if afterName then
                    local columnDefinition = afterName
                    
                    -- Extract column type (handles types with parentheses like VARCHAR(255))
                    local columnType = columnDefinition:match("^([%w_]+%s*%b())")
                    if not columnType then
                        columnType = columnDefinition:match("^([%w_]+)")
                    end
                    
                    if columnType then
                        -- Clean up type and convert to uppercase
                        columnType = columnType:gsub("%s+", ""):upper()
                        
                        -- Check for NOT NULL constraint
                        local isNullable = "YES"
                        if columnDefinition:upper():match("NOT%s+NULL") then
                            isNullable = "NO"
                        end
                        
                        -- Extract DEFAULT value if present
                        local defaultValue = columnDefinition:match("DEFAULT%s+([^%s,]+)")
                        
                        -- Store column information
                        parsedColumns[columnName] = {
                            definition = columnDefinition,
                            type = columnType,
                            null = isNullable,
                            default = defaultValue,
                            position = columnPosition
                        }
                        
                        columnPosition = columnPosition + 1
                    end
                end
            end
        end
    end
    
    return parsedColumns
end

-- ============================================================================
-- TABLE CREATION
-- ============================================================================

-- Create the table using the SQL file
-- @param sqlContent: Full SQL file content
-- @return: true if successful, false otherwise
function Database:createTable(sqlContent)
    -- Find the CREATE TABLE statement for this table
    local searchPattern = "CREATE%s+TABLE[^;]+`?" .. self.tableName .. "`?[^;]*;"
    local createStatement = sqlContent:match(searchPattern)
    
    if not createStatement then
        Debug.debug("[DATABASE] No CREATE TABLE statement found for " .. self.tableName)
        return false
    end
    
    -- Execute the CREATE TABLE statement
    local success, result = pcall(function()
        return MySQL.query.await(createStatement)
    end)
    
    if success and result then
        Debug.debug("[DATABASE] Table " .. self.tableName .. " created successfully")
        return true
    else
        Debug.debug("[DATABASE] Failed to create " .. self.tableName .. " table")
        if not success then
            Debug.debug("[DATABASE] Error: " .. tostring(result))
        end
        return false
    end
end

-- ============================================================================
-- COLUMN MANAGEMENT
-- ============================================================================

-- Add missing columns to the table
-- @param missingColumns: Array of column definitions to add
-- @param parsedColumns: Parsed column definitions from SQL file
function Database:addMissingColumns(missingColumns, parsedColumns)
    local currentColumns = self:getTableColumns(self.tableName)
    
    for _, columnInfo in ipairs(missingColumns) do
        local previousColumn = nil
        local targetPosition = parsedColumns[columnInfo.name].position
        
        -- Find the column that should come before this one
        for existingColumnName, existingColumnData in pairs(currentColumns) do
            if existingColumnData.position == targetPosition - 1 then
                previousColumn = existingColumnName
                break
            end
        end
        
        -- Build ALTER TABLE statement
        local alterStatement
        if previousColumn then
            alterStatement = string.format(
                "ALTER TABLE `%s` ADD COLUMN `%s` %s AFTER `%s`",
                self.tableName,
                columnInfo.name,
                columnInfo.definition,
                previousColumn
            )
        else
            alterStatement = string.format(
                "ALTER TABLE `%s` ADD COLUMN `%s` %s FIRST",
                self.tableName,
                columnInfo.name,
                columnInfo.definition
            )
        end
        
        -- Execute the ALTER TABLE statement
        local success, result = pcall(function()
            return MySQL.query.await(alterStatement)
        end)
        
        if success and result then
            Debug.debug("[DATABASE] Column added successfully: " .. columnInfo.name)
        else
            Debug.debug("[DATABASE] Failed to add column: " .. columnInfo.name)
            if not success then
                Debug.debug("[DATABASE] Error: " .. tostring(result))
            end
        end
    end
end

-- ============================================================================
-- TYPE COMPARISON
-- ============================================================================

-- Normalize and compare column types
-- @param currentColumn: Current column definition from database
-- @param expectedColumn: Expected column definition from SQL file
-- @return: true if types match, false otherwise
function Database:compareColumnTypes(currentColumn, expectedColumn)
    -- Normalize column type for comparison
    local function normalizeType(columnType)
        local normalized = columnType:upper()
        normalized = normalized:gsub("TINYINT%s*%(%s*1%s*%)", "BOOLEAN")
        normalized = normalized:gsub("INT%s*%(%s*11%s*%)", "INT")
        normalized = normalized:gsub("%s+", "")
        return normalized
    end
    
    local normalizedCurrent = normalizeType(currentColumn.type)
    local normalizedExpected = normalizeType(expectedColumn.type)
    
    return normalizedCurrent == normalizedExpected
end

-- ============================================================================
-- COLUMN MODIFICATION
-- ============================================================================

-- Modify an existing column to match expected definition
-- @param columnName: Name of the column to modify
-- @param columnDefinition: New column definition
-- @param previousColumn: Name of the column that should come before this one (optional)
function Database:modifyColumn(columnName, columnDefinition, previousColumn)
    local alterStatement
    
    if previousColumn then
        alterStatement = string.format(
            "ALTER TABLE `%s` MODIFY COLUMN `%s` %s AFTER `%s`",
            self.tableName,
            columnName,
            columnDefinition,
            previousColumn
        )
    else
        alterStatement = string.format(
            "ALTER TABLE `%s` MODIFY COLUMN `%s` %s FIRST",
            self.tableName,
            columnName,
            columnDefinition
        )
    end
    
    local success, result = pcall(function()
        return MySQL.query.await(alterStatement)
    end)
    
    if success and result then
        Debug.debug("[DATABASE] Column modified successfully: " .. columnName)
    else
        Debug.debug("[DATABASE] Failed to modify column: " .. columnName)
        if not success then
            Debug.debug("[DATABASE] Error: " .. tostring(result))
        end
    end
end

-- ============================================================================
-- TABLE STRUCTURE VERIFICATION
-- ============================================================================

-- Verify and update the table structure to match the SQL file
function Database:verifyTableStructure()
    local sqlContent = self:readSQLFile()
    if not sqlContent then
        return
    end
    
    local expectedColumns = self:parseCreateTable(sqlContent)
    
    -- Check if we got any columns
    local hasColumns = false
    for _ in pairs(expectedColumns) do
        hasColumns = true
        break
    end
    
    if not hasColumns then
        Debug.debug("[DATABASE] No columns found in SQL file for " .. self.tableName)
        return
    end
    
    local currentColumns = self:getTableColumns(self.tableName)
    local missingColumns = {}
    local mismatchedColumns = {}
    
    -- Compare expected columns with current columns
    for columnName, expectedColumnData in pairs(expectedColumns) do
        local currentColumnData = currentColumns[columnName]
        
        if not currentColumnData then
            -- Column doesn't exist, needs to be added
            table.insert(missingColumns, {
                name = columnName,
                definition = expectedColumnData.definition,
                position = expectedColumnData.position
            })
        else
            -- Column exists, check if type matches
            local typesMatch = self:compareColumnTypes(expectedColumnData, currentColumns[columnName])
            
            if not typesMatch then
                table.insert(mismatchedColumns, {
                    name = columnName,
                    definition = expectedColumnData.definition,
                    position = expectedColumnData.position
                })
                
                Debug.debug("[DATABASE] Column type mismatch found: " .. columnName)
                Debug.debug("[DATABASE] Required: " .. expectedColumnData.type .. 
                           " Current: " .. currentColumns[columnName].type)
            end
        end
    end
    
    -- Fix columns with incorrect types
    if #mismatchedColumns > 0 then
        Debug.debug("[DATABASE] Modifying columns with incorrect types...")
        
        for _, columnInfo in ipairs(mismatchedColumns) do
            local previousColumn = nil
            
            -- Find the column that should come before this one
            for existingColumnName, existingColumnData in pairs(currentColumns) do
                if existingColumnData.position == columnInfo.position - 1 then
                    previousColumn = existingColumnName
                    break
                end
            end
            
            self:modifyColumn(columnInfo.name, columnInfo.definition, previousColumn)
        end
    end
    
    -- Add missing columns
    if #missingColumns > 0 then
        Debug.debug("[DATABASE] Missing columns found. Starting update process...")
        self:addMissingColumns(missingColumns, expectedColumns)
    end
    
    -- Log completion status
    if #mismatchedColumns == 0 and #missingColumns == 0 then
        Debug.debug("[DATABASE] Database structure verification completed successfully")
    end
end

-- ============================================================================
-- ALTER TABLE PARSING (for additional updates)
-- ============================================================================

-- Parse ALTER TABLE statements from SQL content
-- @param sqlContent: Full SQL file content
-- @return: Table indexed by table name, containing column definitions
function Database:parseAlterTable(sqlContent)
    local alterStatements = {}
    
    for line in sqlContent:gmatch("[^\r\n]+") do
        local tableName, columnName, columnDefinition = line:match(
            "ALTER%s+TABLE%s+`([^`]+)`%s+ADD%s+COLUMN%s+`([^`]+)`%s+(.+);"
        )
        
        if tableName and columnName and columnDefinition then
            if not alterStatements[tableName] then
                alterStatements[tableName] = {}
            end
            
            -- Clean trailing semicolon
            columnDefinition = columnDefinition:gsub(";%s*$", "")
            alterStatements[tableName][columnName] = columnDefinition
        end
    end
    
    return alterStatements
end

-- ============================================================================
-- ALTER TABLE VERIFICATION
-- ============================================================================

-- Verify and apply ALTER TABLE statements
-- @param alterStatements: Table of ALTER TABLE statements parsed from SQL
function Database:verifyAlterations(alterStatements)
    for tableName, columns in pairs(alterStatements) do
        -- Check if table exists
        local tableExists = MySQL.scalar.await("SHOW TABLES LIKE ?", {tableName})
        
        if tableExists then
            local currentColumns = self:getTableColumns(tableName)
            
            for columnName, columnDefinition in pairs(columns) do
                local columnExists = currentColumns[columnName]
                
                if not columnExists then
                    -- Column doesn't exist, add it
                    local alterStatement = string.format(
                        "ALTER TABLE `%s` ADD COLUMN `%s` %s",
                        tableName,
                        columnName,
                        columnDefinition
                    )
                    
                    local success, result = pcall(function()
                        return MySQL.query.await(alterStatement)
                    end)
                    
                    if success and result then
                        Debug.debug("[DATABASE] Column added successfully to " .. 
                                   tableName .. ": " .. columnName)
                    else
                        Debug.debug("[DATABASE] Failed to add column to " .. 
                                   tableName .. ": " .. columnName)
                        if not success then
                            Debug.debug("[DATABASE] Error: " .. tostring(result))
                        end
                    end
                else
                    Debug.debug("[DATABASE] Column already exists in " .. 
                               tableName .. ": " .. columnName)
                end
            end
        else
            Debug.debug("[DATABASE] Table does not exist: " .. tableName)
        end
    end
end

-- ============================================================================
-- MAIN VERIFICATION FUNCTION
-- ============================================================================

-- Verify the entire database structure, creating or updating as needed
function Database:verifyDatabaseStructure()
    local success, errorMessage = pcall(function()
        -- Check if table exists
        local tableExists = MySQL.scalar.await("SHOW TABLES LIKE ?", {self.tableName})
        
        if not tableExists then
            Debug.debug("[DATABASE] Table " .. self.tableName .. " does not exist. Creating...")
            
            local sqlContent = self:readSQLFile()
            if not sqlContent then
                Debug.debug("[DATABASE] Unable to read database.sql file")
                return
            end
            
            local created = self:createTable(sqlContent)
            if created then
                Debug.debug("[DATABASE] Database structure initialized successfully for " .. 
                           self.tableName)
            end
        else
            -- Table exists, verify its structure
            self:verifyTableStructure()
        end
    end)
    
    if not success then
        Debug.debug("[DATABASE] Failed to verify database structure for " .. 
                   self.tableName .. "!")
        Debug.debug("[DATABASE] Error details: " .. tostring(errorMessage))
    end
end