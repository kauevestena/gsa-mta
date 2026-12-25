-- One connected calendar handle per accepted ordinary Bus assignment.
-- Leaving a car never restarts the clock. No player command/acceptance,
-- field acquisition, global time or reward is introduced by this host.
local M={}
GSA.bus_calendar_session=M
local Host=GSA.bus_assignment_host
local sessions,careers={},{}
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local function drop(player,entry)
    if sessions[player]~=entry then return end
    sessions[player]=nil
    if careers[entry.career]==entry then careers[entry.career]=nil end
    Host.invalidate_bound(player,entry.handle)
end
local function finish(player,previous)
    local entry=sessions[player]
    if not entry then return end
    if previous==entry.account then Host.finish_bound(player,entry.handle,previous) end
    drop(player,entry)
end
function M.attach(player,handle)
    local owner=account(player)
    local career=owner and getAccountName(owner)
    if not career or not Host.bound_to(player,handle) then return nil,'login_required' end
    local entry=sessions[player]
    if entry then
        if entry.handle==handle and entry.account==owner then return handle end
        return nil,'calendar_exists'
    end
    if careers[career] then return nil,'calendar_exists' end
    local state=handle.current_assignment(player,owner)
    if not state or state.expired then return nil,'invalid_assignment' end
    entry={account=owner,career=career,handle=handle}
    sessions[player],careers[career]=entry,entry
    return handle
end
function M.resume(player)
    local owner=account(player)
    if not owner then return nil,'login_required' end
    local entry=sessions[player]
    if entry then
        if entry.account==owner and Host.bound_to(player,entry.handle) then return M.handle(player) end
        return nil,'calendar_exists'
    end
    if Host.active_for_account(owner)~=true then return nil,'no_active_assignment' end
    local handle=Host.bind(player)
    if not handle then return nil,'invalid_assignment' end
    local current,why=handle.resume()
    if not current or current.expired then return nil,why or 'invalid_assignment' end
    return M.attach(player,handle)
end
function M.handle(player)
    local entry=sessions[player]
    if not entry or account(player)~=entry.account or not Host.bound_to(player,entry.handle) then return nil end
    local state=entry.handle.current_assignment(player,entry.account)
    return state and not state.expired and entry.handle or nil
end
function M.checkpoint(player)
    local entry=sessions[player]
    if not entry then return nil,'no_active_assignment' end
    if account(player)~=entry.account or not Host.bound_to(player,entry.handle) then
        -- Never infer an old login from a different current account.
        -- Native logout/login handlers have the authoritative old account.
        drop(player,entry)
        return nil,'calendar_changed'
    end
    local current,why=entry.handle.advance()
    if current and current.expired then finish(player,entry.account) end
    -- A failed exact write is not permission to reanchor or discard
    -- connected time. Keep the same handle for retry or explicit recovery.
    return current,why
end
addEventHandler('onPlayerLogin',root,function(previous)
    finish(source,previous)
    M.resume(source)
end)
addEventHandler('onPlayerLogout',root,function(previous)finish(source,previous)end)
addEventHandler('onPlayerQuit',root,function()
    local entry=sessions[source]
    if entry then finish(source,entry.account) end
end)
addEventHandler('onResourceStart',resourceRoot,function()
    for _,p in ipairs(getElementsByType('player')) do M.resume(p) end
end)
addEventHandler('onResourceStop',resourceRoot,function()
    for p,entry in pairs(sessions) do finish(p,entry.account) end
end)
setTimer(function()
    for p in pairs(sessions) do M.checkpoint(p) end
end,30000,0)
return M
