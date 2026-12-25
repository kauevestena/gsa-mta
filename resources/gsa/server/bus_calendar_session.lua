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
-- Do not offer acceptance before native field capture and delivery are
-- connected. This private command reads last committed state only.
local labels={
    en={missing='No committed Bus Corridor assignment. Use /gsabuslane deadline for the hypothetical clock.',
        login='Sign in to view your committed assignment clock.',unavailable='Assignment clock unavailable; try again later.',
        current='Last committed clock (whole seconds): %s; %s.',due='Recommended delivery: %s.',
        expires='Last eligible instant: %s.',lane='Survey lane: %s. Not live acquisition or delivery approval.',
        status={on_time='on time',late='late',expired='expired'},open='open',closed='closed',
        stamp='day %d %02d:%02d:%02d'},
    pt={missing='Nenhuma missão de corredor registrada. Use /gsabuslane deadline para uma simulação do prazo.',
        login='Entre na sua conta para consultar o relógio da missão.',unavailable='Relógio da missão indisponível; tente novamente.',
        current='Último relógio registrado (segundos inteiros): %s; %s.',due='Entrega recomendada: %s.',
        expires='Último instante elegível: %s.',lane='Faixa de coleta: %s. Não valida coleta nem entrega.',
        status={on_time='no prazo',late='atrasado',expired='expirado'},open='aberta',closed='fechada',
        stamp='dia %d %02d:%02d:%02d'},
}
local function stamp(t,s)
    local second=math.floor(s)%86400
    return string.format(t.stamp,math.floor(s/86400)+1,math.floor(second/3600),math.floor(second/60)%60,second%60)
end
addCommandHandler('gsabusclock',function(player,_,language,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local function tell(text)outputChatBox('[GSA Bus] '..text,player,180,230,255)end
    local t=labels[language or 'en']
    if not t or extra~=nil then tell('Use /gsabusclock [en|pt].');return end
    local row,why=Host.snapshot(player)
    if not row then
        tell(why=='login_required' and t.login or (why=='no_active_assignment' and t.missing or t.unavailable));return
    end
    tell(string.format(t.current,stamp(t,row.calendar_s),t.status[row.status]))
    tell(string.format(t.due,stamp(t,row.due_s)))
    tell(string.format(t.expires,stamp(t,row.expires_s)))
    tell(string.format(t.lane,row.lane_open and t.open or t.closed))
end)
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
