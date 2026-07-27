local lockpickAttempts = {}

function ResetLockpickAttempts()
    lockpickAttempts = {}
end

function IsAbleToLockpick(doorId)
    if lockpickAttempts[doorId] and lockpickAttempts[doorId] >= Config.Lockpick.maxAttempts then
        return false
    end
    return true
end

function AddLockpickFailedAttempt(doorId)
    local hasAttempt = lockpickAttempts[doorId]
    if hasAttempt then
        if hasAttempt < Config.Lockpick.maxAttempts then
            lockpickAttempts[doorId] = hasAttempt + 1
        end
    else
        lockpickAttempts[doorId] = 1
    end

    if lockpickAttempts[doorId] >= Config.Lockpick.maxAttempts then -- Reached Max, Give Cooldown to try again
        local startID = _character.ID
        Citizen.SetTimeout(60000 * 15, function()
            if lockpickAttempts[doorId] and characterLoaded and startID == _character.ID then
                lockpickAttempts[doorId] = nil
            end
        end)
    end
end

RegisterNetEvent('Doors:Client:AttemptLockpick', function(item)
    if _lookingAtDoor and _showingDoorInfo and not _showingDoorDisabled then
        local doorId = _lookingAtDoor
        local doorData = DOORS_STATE[doorId]

        if not doorData.canLockpick then
            plsr.Notification:Error("You can't lockpick this door, it's too strong")
        elseif CheckDoorAuth(doorId) then
            plsr.Notification:Error("You can't lockpick a door that you have the keys for...")
        elseif not IsAbleToLockpick(doorId) then
            plsr.Notification:Error("You have already tried lockpicking this door multiple times, it doesn't work...")
        else
            StopShowingDoorInfo()

            plsr.Progress:Progress({
                name = 'door_lockpick',
                duration = Config.Lockpick.animDuration * 1000,
                label = 'Picking the lock',
                canCancel = true,
                controlDisables = {
                    disableMovement = true,
                    disableCarMovement = true,
                    disableMouse = false,
                    disableCombat = true,
                },
                animation = {
                    animDict = 'mp_arresting',
                    anim = 'a_uncuff',
                    flags = 49,
                },
            }, function(cancelled)
                if cancelled then
                    return
                end

                plsr.Callbacks:ServerCallback('Doors:Lockpick', { doorId = doorId, item = item }, function(success, broke)
                    if success then
                        plsr.Sounds.Do.Play:One('doorlocks.ogg', 0.2)
                        plsr.Notification:Success('You lockpicked the door, it is now open')
                    else
                        AddLockpickFailedAttempt(doorId)
                        if broke then
                            plsr.Notification:Error('Your lockpick broke trying to pick that lock')
                        else
                            plsr.Notification:Error('You were unable to pick that lock')
                        end
                    end
                end)
            end)
        end
    end
end)