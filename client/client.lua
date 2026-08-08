initLoaded = false
_showingDoorInfo = false
_lookingAtDoor = false
_lookingAtDoorEntity = nil
_lookingAtDoorCoords = nil
_lookingAtDoorRadius = nil
DOORS_STATE = false
DOORS_IDS = {}
ELEVATOR_STATE = false
_newDuty = false

_showingDoorDisabled = false

DOORS_PERMISSION_CACHE = {}

CreateThread(function()
	plsr.Keybinds:Add("doors_garage_fob", "f10", "keyboard", "Doors - Use Garage Keyfob", function()
		DoGarageKeyFobAction()
	end)

	plsr.Callbacks:RegisterClientCallback("Doors:GetCurrentDoor", function(data, cb)
		cb(_lookingAtDoor)
	end)

	CreateElevators()
	Wait(1000)
	InitDoors()
end)

-- any admin-panel-created door with type='garage' and a captured garageZone gets a zone here, static zones removed for good
local _dbGarageZoneIds = {}

function CreateDatabaseGarageZones(doorDefs)
	for _, id in ipairs(_dbGarageZoneIds) do
		plsr.Polyzone:Remove(id)
	end
	_dbGarageZoneIds = {}

	for k, v in pairs(doorDefs) do
		if v.type == "garage" and v.garageZone then
			local zone = v.garageZone
			local id = "doors_db_garage_" .. k
			plsr.Polyzone.Create:Box(id, vector3(zone.x, zone.y, zone.z), zone.length, zone.width, {
				heading = zone.heading,
				minZ = zone.minZ,
				maxZ = zone.maxZ,
			}, {
				door_garage_id = v.identifier or k,
			})
			_dbGarageZoneIds[#_dbGarageZoneIds + 1] = id
		end
	end
end

local rLimited = false

function DoGarageKeyFobAction()
	if plsr.State.flags.loggedIn and not rLimited then
		local playerCoords = GetEntityCoords(GLOBAL_PED)
		local inZone = plsr.Polyzone:IsCoordsInZone(playerCoords, false, "door_garage_id")
		if inZone and inZone.door_garage_id then
			if plsr.Doors:CheckRestriction(inZone.door_garage_id) then
				plsr.Callbacks:ServerCallback("Doors:ToggleLocks", inZone.door_garage_id, function(success, newState)
					if success then
						if newState then
							plsr.UISounds.Play:FrontEnd(-1, "OOB_Cancel", "GTAO_FM_Events_Soundset")
						else
							plsr.UISounds.Play:FrontEnd(-1, "Bomb_Disarmed", "GTAO_Speed_Convoy_Soundset")
						end
					end
				end)
			else
				plsr.UISounds.Play:FrontEnd(-1, "Hack_Failed", "DLC_HEIST_BIOLAB_PREP_HACKING_SOUNDS")
				plsr.Notification:Error("Not Authorized")
			end
		end

		rLimited = true
		Citizen.SetTimeout(650, function()
			rLimited = false
		end)
	end
end

-- reverses native handle -> doorId, since a double door's two leaves share one doorId
HANDLE_TO_DOOR_ID = {}

local function leafHandle(doorId, leafIndex)
	return doorId + (leafIndex - 1) * 100000000
end

function InitDoors()
	if initLoaded then
		return
	end
	initLoaded = true
	DOORS_STATE = {}
	ELEVATOR_STATE = {}
	plsr.Callbacks:ServerCallback("Doors:Fetch", {}, function(doorDefs, fetchedDoors, fetchedElevators)
		for k, v in pairs(doorDefs) do
			if v.id and not DOORS_IDS[v.id] then
				DOORS_IDS[v.id] = k
			end

			local doorData = v
			doorData.doorId = k
			doorData.locked = fetchedDoors[k] and fetchedDoors[k].locked
			doorData.disabledUntil = fetchedDoors[k] and fetchedDoors[k].disabledUntil

			local handles = {}
			for i, leaf in ipairs(doorData.doors or {}) do
				local handle = leafHandle(k, i)
				handles[i] = handle
				HANDLE_TO_DOOR_ID[handle] = k

				AddDoorToSystem(handle, leaf.model, leaf.coords.x, leaf.coords.y, leaf.coords.z)

				if type(doorData.autoRate) == "number" and doorData.autoRate > 0.0 then
					DoorSystemSetAutomaticRate(handle, doorData.autoRate + 0.0, 0, 1)
				end

				if type(doorData.autoDist) == "number" and doorData.autoDist > 0.0 then
					DoorSystemSetAutomaticDistance(handle, doorData.autoDist + 0.0, 0, 1)
				end

				DoorSystemSetDoorState(handle, doorData.locked and 1 or 0)

				if doorData.holdOpen then
					DoorSystemSetHoldOpen(handle, true)
				end

				if fetchedDoors[k] and fetchedDoors[k].forcedOpen then
					DoorSystemSetOpenRatio(handle, -1.0)
					DoorSystemSetDoorState(handle, 1)
				end
			end
			doorData.handles = handles

			DOORS_STATE[k] = doorData
		end

		CreateDatabaseGarageZones(doorDefs)

		for k, v in ipairs(_elevatorConfig) do
			for k2, v2 in pairs(v.floors) do
				v2.locked = fetchedElevators[k].floors[k2].locked
			end
			ELEVATOR_STATE[k] = v
		end

		CreateElevators()
	end)
end

-- fired after any admin Doors CRUD change, drops every door and rebuilds from a fresh fetch
RegisterNetEvent("Doors:Client:Resync", function()
	StopShowingDoorInfo()
	_lookingAtDoor = false
	_lookingAtDoorEntity = nil
	_lookingAtDoorCoords = nil

	if DOORS_STATE then
		for k, v in pairs(DOORS_STATE) do
			for _, handle in ipairs(v.handles or { k }) do
				RemoveDoorFromSystem(handle)
			end
		end
	end

	initLoaded = false
	DOORS_IDS = {}
	HANDLE_TO_DOOR_ID = {}
	InitDoors()
end)

function CreateElevators()
	if ELEVATOR_STATE then
		for k, v in pairs(ELEVATOR_STATE) do
			if v.floors then
				for floorId, floorData in pairs(v.floors) do
					if floorData.zone then
						if #floorData.zone > 0 then
							for j, b in ipairs(floorData.zone) do
								CreateElevatorFloorTarget(b, k, floorId, j)
							end
						else
							CreateElevatorFloorTarget(floorData.zone, k, floorId, 1)
						end
					end
				end
			end
		end
	end
end

function CreateElevatorFloorTarget(zoneData, elevatorId, floorId, zoneId)
	plsr.Targeting.Zones:AddBox(
		("elevators_" .. elevatorId .. "_level_" .. floorId .. "_" .. zoneId),
		"elevator",
		zoneData.center,
		zoneData.length,
		zoneData.width,
		{
			heading = zoneData.heading,
			minZ = zoneData.minZ,
			maxZ = zoneData.maxZ,
		},
		{
			{
				icon = "elevator",
				text = "Use Elevator",
				event = "Doors:Client:OpenElevator",
				data = {
					elevator = elevatorId,
					floor = floorId,
				},
				minDist = 3.0,
				isEnabled = function()
					return (
						not plsr.State.character.ICU
						or plsr.State.character.ICU.Released
					) and not plsr.State.flags.isCuffed
				end,
			},
		},
		3.0,
		true
	)
end

DOORS = {
	IsLocked = function(self, doorId)
		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		if DOORS_STATE and DOORS_STATE[doorId] and DOORS_STATE[doorId].locked then
			return true
		end
		return false
	end,
	CheckRestriction = function(self, doorId)
		if not DOORS_STATE then
			return false
		end

		if type(doorId) == "string" then
			doorId = DOORS_IDS[doorId]
		end

		local doorData = DOORS_STATE[doorId]
		if doorData and plsr.State.flags.loggedIn then
			if type(doorData.restricted) ~= "table" or #doorData.restricted == 0 then
				return true
			end

			if plsr.Jobs.Permissions:HasJob("dgang", false, false, 99, true) then
				return true
			end

			local stateId = plsr.State.character.SID

			for k, v in ipairs(doorData.restricted) do
				if v.type == "character" then
					if stateId == v.SID then
						return true
					end
				elseif v.type == "job" then
					if v.job then
						if
							plsr.Jobs.Permissions:HasJob(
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
						if plsr.Jobs.Permissions:HasPermission(v.jobPermission) then
							return true
						end
					end
				elseif v.type == "propertyData" then
					if plsr.Properties.Keys:HasAccessWithData(v.key, v.value) then
						return true
					end
				end
			end
		end
		return false
	end,
	GetCurrentDoor = function(self)
		return _lookingAtDoor or false, _lookingAtDoorEntity or false, _lookingAtDoorCoords or false, _lookingAtDoorRadius or false, _lookingAtDoorSpecial or false
	end
}

AddEventHandler("Proxy:Shared:RegisterReady", function()
	exports["pulsar_core"]:RegisterComponent("Doors", DOORS)
end)

function CheckDoorAuth(doorId)
	if
		DOORS_STATE[doorId].hasPermission == nil
		or (GetGameTimer() - DOORS_STATE[doorId].lastPermissionCheck) >= 60000
		or DOORS_STATE[doorId].lastDutyCheck ~= _newDuty
	then
		DOORS_STATE[doorId].hasPermission = plsr.Doors:CheckRestriction(doorId)
		DOORS_STATE[doorId].lastPermissionCheck = GetGameTimer()
		DOORS_STATE[doorId].lastDutyCheck = plsr.State.flags.onDuty
		return DOORS_STATE[doorId].hasPermission
	end
	return DOORS_STATE[doorId].hasPermission
end

function StopShowingDoorInfo()
	if not _showingDoorInfo then
		return
	end
	plsr.Action:Hide("doors")
	_showingDoorInfo = false
end

function StartShowingDoorInfo(doorId)
	_showingDoorInfo = doorId
	_showingDoorDisabled = false

	if DOORS_STATE[doorId].disabledUntil and DOORS_STATE[doorId].disabledUntil > GetCloudTimeAsInt() then
		_showingDoorDisabled = true
		plsr.Action:Show("doors", "This Door is Disabled")
		return
	end

	local actionMsg = "{keybind}primary_action{/keybind} "
		.. (DOORS_STATE[doorId].locked and "Unlock Door" or "Lock Door")
	plsr.Action:Show("doors", actionMsg)
end

function StartCharacterThreads()
	ResetLockpickAttempts()
	GLOBAL_PED = PlayerPedId()

	CreateThread(function()
		while plsr.State.flags.loggedIn do
			GLOBAL_PED = PlayerPedId()
			Wait(5000)
		end
	end)
end

function UselessWrapper()
	local p = promise.new()
	CreateThread(function()
		p:resolve(DoorSystemGetActive())
	end)
	return Citizen.Await(p)
end

AddEventHandler("Targeting:Client:TargetChanged", function(entity)
	if DOORS_STATE and entity and IsEntityAnObject(entity) then
		local allSystemDoors = UselessWrapper()
		if not allSystemDoors then
			return
		end

		for k, v in ipairs(allSystemDoors) do
			if v[2] == entity then
				local doorId = HANDLE_TO_DOOR_ID[v[1]] or v[1]
				if DOORS_STATE[doorId] then
					_lookingAtDoor = doorId
					_lookingAtDoorEntity = v[2]
					_lookingAtDoorCoords = GetEntityCoords(v[2])
					_lookingAtDoorRadius = DOORS_STATE[doorId].maxDist or 2.0
					_lookingAtDoorSpecial = DOORS_STATE[doorId].special

					if not _lookingAtDoorSpecial then
						CreateThread(function()
							while _lookingAtDoor == doorId do
								local dist = #(_lookingAtDoorCoords - GetEntityCoords(GLOBAL_PED))
								local canSee = dist <= _lookingAtDoorRadius and CheckDoorAuth(_lookingAtDoor)
								if not _showingDoorInfo and canSee then
									StartShowingDoorInfo(_lookingAtDoor)
								elseif _showingDoorInfo and not canSee then
									StopShowingDoorInfo()
								end
								Wait(500)
							end
							StopShowingDoorInfo()
						end)
					end
				end
			end
		end
	elseif _lookingAtDoor then
		_lookingAtDoor = false
		_lookingAtDoorEntity = nil
		_lookingAtDoorCoords = nil
		StopShowingDoorInfo()
	end
end)

AddEventHandler("Keybinds:Client:KeyUp:primary_action", function()
	if _lookingAtDoor and _showingDoorInfo and not _showingDoorDisabled then
		StopShowingDoorInfo()
		DoorAnim()
		plsr.Callbacks:ServerCallback("Doors:ToggleLocks", _lookingAtDoor, function(success, newState)
			if success then
				plsr.Sounds.Do.Play:One("doorlocks.ogg", 0.2)
			end
		end)
	end
end)

RegisterNetEvent("Characters:Client:Spawn")
AddEventHandler("Characters:Client:Spawn", function()
	StartCharacterThreads()
	StopShowingDoorInfo()
end)

RegisterNetEvent("Characters:Client:Logout")
AddEventHandler("Characters:Client:Logout", function()
	StopShowingDoorInfo()
end)

-- RegisterNetEvent("Characters:Client:SetData")
-- AddEventHandler("Characters:Client:SetData", function(cData)
-- 	showing = false
-- end)

RegisterNetEvent("Doors:Client:UpdateState", function(door, state)
	if DOORS_STATE and DOORS_STATE[door] then
		DOORS_STATE[door].locked = state
		local handles = DOORS_STATE[door].handles or { door }

		if DOORS_STATE[door].forcedOpen then
			for _, handle in ipairs(handles) do
				DoorSystemSetDoorState(handle, 0)
			end
			Wait(250)
			for _, handle in ipairs(handles) do
				DoorSystemSetOpenRatio(handle, 0.0)
			end
			DOORS_STATE[door].forcedOpen = false
		end

		for _, handle in ipairs(handles) do
			DoorSystemSetDoorState(handle, state and 1 or 0)
		end

		if _showingDoorInfo == door then
			StartShowingDoorInfo(door)
		end
	end
end)

RegisterNetEvent("Doors:Client:SetForcedOpen", function(door)
	if DOORS_STATE and DOORS_STATE[door] then
		DOORS_STATE[door].forcedOpen = true

		for _, handle in ipairs(DOORS_STATE[door].handles or { door }) do
			DoorSystemSetOpenRatio(handle, -1.0)
			DoorSystemSetDoorState(handle, 1)
		end
	end
end)

RegisterNetEvent("Doors:Client:DisableDoor", function(door, state)
	if DOORS_STATE and DOORS_STATE[door] then
		DOORS_STATE[door].disabledUntil = state

		if _showingDoorInfo == door then
			StartShowingDoorInfo(door)
		end
	end
end)

RegisterNetEvent("Doors:Client:UpdateElevatorState", function(elevator, floor, state)
	if ELEVATOR_STATE[elevator] and ELEVATOR_STATE[elevator].floors and ELEVATOR_STATE[elevator].floors[floor] then
		ELEVATOR_STATE[elevator].floors[floor].locked = state
	end
end)

function DoorAnim()
	CreateThread(function()
		while not HasAnimDictLoaded("anim@heists@keycard@") do
			RequestAnimDict("anim@heists@keycard@")
			Wait(10)
		end

		TaskPlayAnim(PlayerPedId(), "anim@heists@keycard@", "exit", 8.0, 1.0, -1, 48, 0, 0, 0, 0)
		Wait(750)
		StopAnimTask(PlayerPedId(), "anim@heists@keycard@", "exit", 1.0)
	end)
end

RegisterNetEvent("Job:Client:DutyChanged", function(state)
	_newDuty = state
end)
