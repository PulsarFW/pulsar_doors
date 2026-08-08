DOORS_CACHE = {}
DOORS_IDS = {}
ELEVATOR_CACHE = {}

CreateThread(function()
	RegisterCallbacks()
	RegisterItems()

	RunStartup()
end)

local _doorsTableReady = false
function EnsureDoorsTable(callback)
	if _doorsTableReady then
		if callback then callback() end
		return
	end
	plsr.Database:Query(
		"CREATE TABLE IF NOT EXISTS `doors` (`id` BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, `identifier` VARCHAR(64) NULL UNIQUE, `type` VARCHAR(16) NOT NULL DEFAULT 'standard', `category` VARCHAR(32) NOT NULL DEFAULT 'misc', `label` VARCHAR(64) NULL, `data` JSON NOT NULL, `created_at` INT UNSIGNED NOT NULL, `updated_at` INT UNSIGNED NOT NULL)",
		nil,
		function()
			_doorsTableReady = true
			if callback then callback() end
		end
	)
end

local _startup = false
function RunStartup()
	if _startup then
		return
	end
	_startup = true

	EnsureDoorsTable(function()
		LoadDoorsFromDatabase()
	end)

	for k, v in ipairs(_elevatorConfig) do
		ELEVATOR_CACHE[k] = {
			floors = {},
		}

		for k2, v2 in pairs(v.floors) do
			ELEVATOR_CACHE[k].floors[k2] = {
				locked = v2.defaultLocked or false,
			}
		end
	end

	plsr.Logger:Trace("Doors", "Loaded ^2" .. #_elevatorConfig .. "^7 Elevators")
end

-- rebuilds _doorConfig/DOORS_CACHE/DOORS_IDS from the `doors` table, keyed by numeric id now
function LoadDoorsFromDatabase(callback)
	plsr.Database:Query("SELECT `id`, `identifier`, `type`, `category`, `label`, `data` FROM `doors`", nil, function(success, rows)
		if not success then
			plsr.Logger:Error("Doors", "Failed To Load Doors From Database")
			if callback then callback() end
			return
		end

		_doorConfig = {}
		DOORS_CACHE = {}
		DOORS_IDS = {}

		for _, row in ipairs(rows) do
			local ok, data = pcall(json.decode, row.data)
			if ok and type(data) == "table" and type(data.doors) == "table" and data.doors[1] then
				data.dbId = row.id
				data.id = row.identifier
				data.identifier = row.identifier
				data.type = row.type
				data.category = row.category
				data.label = row.label

				_doorConfig[row.id] = data
				DOORS_CACHE[row.id] = { locked = data.locked and true or false }

				if row.identifier then
					DOORS_IDS[row.identifier] = row.id
				end

				if data.aliases then
					for _, alias in ipairs(data.aliases) do
						DOORS_IDS[alias] = row.id
					end
				end
			else
				plsr.Logger:Warn("Doors", "Skipped Malformed Door Row: " .. tostring(row.id))
			end
		end

		plsr.Logger:Trace("Doors", "Loaded ^2" .. #rows .. "^7 Doors From Database")
		if callback then callback() end
	end)
end

function RegisterItems()
	plsr.Inventory.Items:RegisterUse('lockpick', 'Doors', function(source, item)
		TriggerClientEvent('Doors:Client:AttemptLockpick', source, item)
	end)
end

function RegisterCallbacks()
	plsr.Callbacks:RegisterServerCallback("Doors:Fetch", function(source, data, cb)
		cb(_doorConfig, DOORS_CACHE, ELEVATOR_CACHE)
	end)

	plsr.Callbacks:RegisterServerCallback("Doors:ToggleLocks", function(source, doorId, cb)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local targetDoor = _doorConfig[doorId]
		if targetDoor and not IsDoorDisabled(doorId) and CheckPlayerAuth(source, targetDoor.restricted) then
			local newState = plsr.Doors:SetLock(doorId)
			if newState == nil then
				cb(false, false)
			else
				cb(true, newState)
			end
		else
			cb(false)
		end
	end)

	---@param data table  { doorId, item } - item is the lockpick slot passed through from RegisterUse, for breaking it on failure
	---@return boolean success
	---@return boolean broke  Whether the lockpick item broke on this attempt
	plsr.Callbacks:RegisterServerCallback("Doors:Lockpick", function(source, data, cb)
		local doorId = data and data.doorId
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local targetDoor = _doorConfig[doorId]
		if not targetDoor or not targetDoor.canLockpick or CheckPlayerAuth(source, targetDoor.restricted) then
			cb(false, false)
			return
		end

		if math.random(100) <= Config.Lockpick.chance then
			local newState = plsr.Doors:SetLock(doorId, false)
			cb(newState ~= nil, false)
			return
		end

		local broke = data.item and math.random(100) <= 40
		if broke then
			plsr.Inventory.Items:RemoveSlot(data.item.Owner, data.item.Name, 1, data.item.Slot, 1)
		end
		cb(false, broke)
	end)

	plsr.Callbacks:RegisterServerCallback("Doors:Elevators:ToggleLocks", function(source, data, cb)
		local targetElevator = _elevatorConfig[data.elevator]
		if targetElevator and targetElevator.canLock and CheckPlayerAuth(source, targetElevator.canLock) then
			local newState = plsr.Doors:SetElevatorLock(data.elevator, data.floor)
			if newState == nil then
				cb(false, false)
			else
				cb(true, newState)
			end
		else
			cb(false)
		end
	end)

	plsr.Callbacks:RegisterServerCallback("Doors:Elevator:Validate", function(source, data, cb)
		plsr.Pwnzor.Players:TempPosIgnore(source)
		cb()
	end)
end

DOORS = {
	-- a double door is one row with two leaves now, locking it only ever touches this one doorId
	SetLock = function(self, doorId, newState)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local doorData = _doorConfig[doorId]

		if doorData then
			local isLocked = DOORS_CACHE[doorId].locked
			if newState == nil then
				newState = not isLocked
			end

			if newState ~= isLocked then
				DOORS_CACHE[doorId].locked = newState

				if DOORS_CACHE[doorId].forcedOpen then
					DOORS_CACHE[doorId].forcedOpen = false
				end

				TriggerClientEvent("Doors:Client:UpdateState", -1, doorId, newState)
			end
			return newState
		end
		return nil
	end,
	IsLocked = function(self, doorId)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local doorData = _doorConfig[doorId]
		if doorData then
			return DOORS_CACHE[doorId].locked
		end
		return false
	end,
	SetForcedOpen = function(self, doorId)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		if DOORS_CACHE[doorId] then
			DOORS_CACHE[doorId].forcedOpen = true

			TriggerClientEvent("Doors:Client:SetForcedOpen", -1, doorId)
		end
	end,
	SetElevatorLock = function(self, elevatorId, floorId, newState)
		local data = _elevatorConfig[elevatorId]

		if
			data
			and ELEVATOR_CACHE[elevatorId]
			and ELEVATOR_CACHE[elevatorId].floors
			and ELEVATOR_CACHE[elevatorId].floors[floorId]
		then
			local isLocked = ELEVATOR_CACHE[elevatorId].floors[floorId].locked
			if newState == nil then
				newState = not isLocked
			end

			if data and newState ~= isLocked then
				ELEVATOR_CACHE[elevatorId].floors[floorId].locked = newState
				TriggerClientEvent("Doors:Client:UpdateElevatorState", -1, elevatorId, floorId, newState)
			end
			return newState
		end
		return nil
	end,
	DisableDoor = function(self, doorId, seconds)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local doorData = _doorConfig[doorId]

		if doorData then
			local endTime = os.time() + seconds
			DOORS_CACHE[doorId].disabledUntil = endTime

			TriggerClientEvent("Doors:Client:DisableDoor", -1, doorId, endTime)
		end
		return nil
	end,
	GetAllDoors = function(self)
		local list = {}
		for _, data in pairs(_doorConfig) do
			list[#list + 1] = data
		end
		return list
	end,
	GetDoor = function(self, doorId)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end
		return _doorConfig[doorId]
	end,
	CreateDoor = function(self, doorData)
		if not (doorData and type(doorData.doors) == "table" and doorData.doors[1]) then
			return false
		end

		local now = os.time()
		local payload = json.encode({
			doors = doorData.doors,
			locked = doorData.locked and true or false,
			autoRate = doorData.autoRate,
			autoDist = doorData.autoDist,
			holdOpen = doorData.holdOpen,
			special = doorData.special,
			maxDist = doorData.maxDist,
			canLockpick = doorData.canLockpick,
			restricted = doorData.restricted,
			garageZone = doorData.garageZone,
		})

		local p = promise.new()
		plsr.Database:Insert(
			"INSERT INTO `doors` (`identifier`, `type`, `category`, `label`, `data`, `created_at`, `updated_at`) VALUES (?, ?, ?, ?, ?, ?, ?)",
			{ doorData.identifier, doorData.type or "standard", doorData.category or "misc", doorData.label, payload, now, now },
			function(success, newId)
				p:resolve(success and newId or false)
			end
		)

		local newId = Citizen.Await(p)
		if not newId then
			return false
		end

		plsr.Doors:RefreshAllClients()
		return newId
	end,
	EditDoor = function(self, doorId, doorData)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local existing = _doorConfig[doorId]
		if not existing then
			return false
		end

		-- and/or would treat an intentional `false` as "not provided", so booleans need a real nil-check
		local function pick(newValue, oldValue)
			if newValue == nil then
				return oldValue
			end
			return newValue
		end

		local merged = {
			doors = (doorData.doors and doorData.doors[1]) and doorData.doors or existing.doors,
			locked = pick(doorData.locked, existing.locked),
			autoRate = doorData.autoRate ~= nil and doorData.autoRate or existing.autoRate,
			autoDist = doorData.autoDist ~= nil and doorData.autoDist or existing.autoDist,
			holdOpen = pick(doorData.holdOpen, existing.holdOpen),
			special = pick(doorData.special, existing.special),
			maxDist = doorData.maxDist ~= nil and doorData.maxDist or existing.maxDist,
			canLockpick = pick(doorData.canLockpick, existing.canLockpick),
			restricted = doorData.restricted ~= nil and doorData.restricted or existing.restricted,
			garageZone = doorData.garageZone ~= nil and doorData.garageZone or existing.garageZone,
			aliases = existing.aliases,
		}

		local p = promise.new()
		plsr.Database:Update(
			"UPDATE `doors` SET `identifier` = ?, `type` = ?, `category` = ?, `label` = ?, `data` = ?, `updated_at` = ? WHERE `id` = ?",
			{
				doorData.identifier ~= nil and doorData.identifier or existing.id,
				doorData.type or existing.type,
				doorData.category or existing.category,
				doorData.label ~= nil and doorData.label or existing.label,
				json.encode(merged),
				os.time(),
				doorId,
			},
			function(success)
				p:resolve(success)
			end
		)

		local success = Citizen.Await(p)
		if success then
			plsr.Doors:RefreshAllClients()
		end
		return success
	end,
	RemoveDoor = function(self, doorId)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		if not _doorConfig[doorId] then
			return false
		end

		local p = promise.new()
		plsr.Database:Update("DELETE FROM `doors` WHERE `id` = ?", { doorId }, function(success)
			p:resolve(success)
		end)

		local success = Citizen.Await(p)
		if success then
			plsr.Doors:RefreshAllClients()
		end
		return success
	end,
	RefreshAllClients = function(self)
		LoadDoorsFromDatabase(function()
			TriggerClientEvent("Doors:Client:Resync", -1)
		end)
	end,
}

AddEventHandler("Proxy:Shared:RegisterReady", function()
	exports["pulsar_core"]:RegisterComponent("Doors", DOORS)
end)

function IsDoorDisabled(doorId)
	if DOORS_CACHE[doorId] and DOORS_CACHE[doorId].disabledUntil then
		return DOORS_CACHE[doorId].disabledUntil >= os.time()
	end
	return false
end

function CheckPlayerAuth(source, doorPermissionData)
	if type(doorPermissionData) ~= "table" or #doorPermissionData == 0 then
		return true
	end

	local char = plsr.Fetch:CharacterSource(source)
	if char then
		local stateId = char:GetData("SID")

		if plsr.Jobs.Permissions:HasJob(source, "dgang", false, false, 99, true) then
			return true
		end

		for k, v in ipairs(doorPermissionData) do
			if v.type == "character" then
				if stateId == v.SID then
					return true
				end
			elseif v.type == "job" then
				if v.job then
					if
						plsr.Jobs.Permissions:HasJob(
							source,
							v.job,
							v.workplace,
							v.grade,
							v.gradeLevel,
							v.reqDuty,
							v.jobPermission
						)
					then
						return true
					end
				elseif v.jobPermission then
					if plsr.Jobs.Permissions:HasPermission(source, v.jobPermission) then
						return true
					end
				end
			elseif v.type == "propertyData" then
				if plsr.Properties.Keys:HasAccessWithData(source, v.key, v.value) then
					return true
				end
			end
		end
	end
	return false
end

