-- Disposable, player-placed rehearsal of the original horizontal 4 m / 5 s
-- occupation rule. This is not an Old Center map placement or a career award.
local sessions = {}
local wrap, interval, timeout = 4294967296, 100, 120000
local marks = {
    zero = {en='Zero Stone of São Datum',pt='Marco Zero de São Datum'},
    clock = {en='Old Commerce Clock Bench',pt='Referência do Relógio do Comércio'}
}
local locales = {en=true,pt=true}
-- Original act_landmark_occupy recording; read-only reference from shared
-- original-field-dispatch 0.1.0. This rehearsal never logs a career landmark.
local original_instruction = {
    en='Original instruction (reference only) — Dona Clara: Hold position for five seconds over the brass cap to log the landmark in Geopedia.',
    pt='Instrução original (apenas referência) — Dona Clara: Permaneça imóvel por cinco segundos sobre o pino para registrar o marco na Geopédia.'
}
local words = {
    en={start='Practice mark placed: %s. Stay or step away and return; remain on foot within 4 m horizontally for 5 s. No campaign reward.',
        status='Practice: %.2f m horizontally; %.1f / 5 s sampled hold.', outside='Return to the practice mark on foot.',
        complete='Five-second practice occupation complete. The original would credit 25 Coords once; no Coords or history were unlocked here.',
        stopped='Practice mark removed.', timeout='Practice expired; no progress saved.',
        location='Choose an outdoor, level, safe practice location on foot.', failure='Could not place a private practice mark.'},
    pt={start='Marco simulado: %s. Fique ou afaste-se e volte; permaneça a pé a até 4 m na horizontal por 5 s. Sem recompensa de campanha.',
        status='Exercício: %.2f m na horizontal; %.1f / 5 s de ocupação amostrada.',outside='Volte a pé ao marco simulado.',
        complete='Ocupação simulada de cinco segundos concluída. No original são 25 Coords uma vez; aqui não há recompensa nem desbloqueio.',
        stopped='Marco simulado removido.',timeout='Exercício expirado; sem progresso salvo.',
        location='Escolha um local de exercício externo, plano e seguro, a pé.',failure='Não foi possível criar o marco privado.'}
}
local function say(player,text) outputChatBox('[GSA Landmark Practice] '..text,player,180,230,255) end
local function player_valid(p) return isElement(p) and getElementType(p)=='player' end
local function finite(x) return type(x)=='number' and math.abs(x)<math.huge end
local function on_foot(p)
    return player_valid(p) and not isPedDead(p) and not getPedOccupiedVehicle(p) and isPedOnGround(p)
end
local function clear(p)
    local s=sessions[p]
    if not s then return end
    sessions[p]=nil
    if s.timer and isTimer(s.timer) then killTimer(s.timer) end
    if isElement(s.blip) then destroyElement(s.blip) end
end
local function distance(p,s)
    if not on_foot(p) or getElementDimension(p)~=s.dimension or getElementInterior(p)~=s.interior then return nil end
    local x,y,z=getElementPosition(p)
    if not finite(x) or not finite(y) or not finite(z) then return nil end
    return math.sqrt((x-s.x)^2+(y-s.y)^2)
end
local function sample(p,s)
    if sessions[p]~=s then return end
    if not player_valid(p) then return clear(p) end
    local now=getTickCount()%wrap
    local step=(now-s.last)%wrap
    s.last=now
    if (now-s.started)%wrap>=timeout then
        say(p,words[s.lang].timeout);return clear(p)
    end
    local r=distance(p,s)
    local qualifies=r and r<=4
    -- First qualifying sample starts at zero; unobserved long intervals,
    -- leaving the radius, changing platform or world never count.
    if not qualifies or step>250 or step==0 or not s.qualified then
        s.held=0
    else
        s.held=s.held+step
    end
    s.qualified=qualifies==true
    if s.held>=5000 then
        say(p,words[s.lang].complete)
        return clear(p)
    end
end

addCommandHandler('gsalandmarkwalk',function(p,_,action,mark,lang,extra)
    if not player_valid(p) then return end
    local s=sessions[p]
    if not extra and action=='stop' and not mark and not lang and s then
        say(p,words[s.lang].stopped);return clear(p)
    end
    if not extra and action=='status' and not mark and not lang and s then
        local r=distance(p,s)
        return say(p,r and words[s.lang].status:format(r,r<=4 and s.held/1000 or 0) or words[s.lang].outside)
    end
    lang=lang or 'en'
    if extra or action~='start' or not marks[mark] or not locales[lang] then
        return say(p,'Use /gsalandmarkwalk start <zero|clock> [en|pt], status or stop.')
    end
    local text=words[lang]
    if not on_foot(p) or getElementInterior(p)~=0 then return say(p,text.location) end
    local x,y,z=getElementPosition(p)
    if not finite(x) or not finite(y) or not finite(z) then return say(p,text.location) end
    local dim=getElementDimension(p)
    local blip=createBlip(x,y,z,0,2,225,168,58,255,0,120,p)
    if not blip or not setElementDimension(blip,dim) then
        if blip then destroyElement(blip) end
        return say(p,text.failure)
    end
    local now=getTickCount()%wrap
    local fresh={x=x,y=y,z=z,dimension=dim,interior=0,lang=lang,blip=blip,last=now,started=now,held=0,qualified=false}
    fresh.timer=setTimer(function() sample(p,fresh) end,interval,0)
    if not fresh.timer then destroyElement(blip);return say(p,text.failure) end
    clear(p)
    sessions[p]=fresh
    say(p,original_instruction[lang])
    return say(p,text.start:format(marks[mark][lang]))
end)
-- Brief vehicle transitions can fall between sampled positions. Reset the
-- practice hold immediately, without asserting the original campaign policy.
addEventHandler('onPlayerVehicleEnter',root,function()
    local s=sessions[source]
    if s then s.held=0;s.qualified=false end
end)
for _,event in ipairs({'onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function() clear(source) end)
end
addEventHandler('onResourceStop',resourceRoot,function()
    for p in pairs(sessions) do clear(p) end
end)
