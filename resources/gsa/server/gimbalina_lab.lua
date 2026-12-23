-- A player-controlled, discrete-time rehearsal of the original mascot state
-- machine. No actual animal, campaign inventory, account, camera or hazard.
local Recovery=GSA.gimbalinaRecovery
local sessions={}
local startles={horn=true,pothole=true,dog=true,fireworks=true}
local locales={en=true,pt=true}
local usage='/gsagimbalinalab start [en|pt], horn|pothole|dog|fireworks, corn, wait|rest <s>, office, status, stop.'
local words={
    en={banner='Gimbalina recovery lab: practice time moves only when you use wait or rest. No real corn, camera or campaign changes.',
        state='Stress %s/100 · corn cooldown %s s · max-stress hold %s s · %s · safe retreats %d.',
        here='present',away='retreated unharmed',corn='Practice corn accepted.',denied='Corn unavailable in this state.',
        cluck='Original script (reference only): Gimbalina: Steady cluck! Gimbalina stabilized the gimbal and settled optical jitter.',
        office='Practice Office return. Earlier observations and real progress are untouched.',stop='Practice discarded.',
        delta='Use a positive duration in seconds, up to 120 (at most three decimal places).'},
    pt={banner='Laboratório de recuperação: o tempo simulado só avança com wait ou rest. Não muda milho, câmera nem campanha reais.',
        state='Estresse %s/100 · espera do milho %s s · tempo no máximo %s s · %s · afastamentos seguros %d.',
        here='presente',away='afastou-se ilesa',corn='Milho simulado aceito.',denied='Milho indisponível nesse estado.',
        cluck='Roteiro original (apenas referência): Gimbalina: Cocoricó estável! Gimbalina alinhou o cardã e zerou o tremor da câmera.',
        office='Retorno simulado ao Escritório. Observações e progresso reais permanecem intactos.',stop='Exercício descartado.',
        delta='Informe um tempo positivo em segundos, até 120 (no máximo três casas decimais).'}
}
local function tell(p,s) outputChatBox('[GSA Gimbalina Lab] '..s,p,180,230,255) end
local function decimal(s)
    if type(s)~='string' or #s>8 then return nil end
    s=s:gsub(',','.')
    if not (s:match('^%d+%.?%d*$') or s:match('^%.%d+$')) then return nil end
    local fraction=s:match('%.(%d+)$')
    if fraction and #fraction>3 then return nil end
    local n=tonumber(s)
    if not n or n<=0 or n>120 then return nil end
    return n
end
local function show(p,session)
    local s=session.state
    local text=words[session.lang]
    local function n(v)
        local f=string.format('%.3f',v)
        return session.lang=='pt' and (f:gsub('%.',',')) or f
    end
    tell(p,text.state:format(n(s.stress),n(s.cooldown_s),n(s.max_hold_s),
        s.fled and text.away or text.here,s.retreat_count))
end
addCommandHandler('gsagimbalinalab',function(p,_,action,arg,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    local session=sessions[p]
    if action=='start' and not extra and (not arg or locales[arg]) then
        local lang=arg or 'en'
        session={lang=lang,state={stress=0,cooldown_s=0,max_hold_s=0,fled=false,retreat_count=0,injured=false}}
        sessions[p]=session
        tell(p,words[lang].banner);return show(p,session)
    end
    if not session or extra then return tell(p,usage) end
    local text=words[session.lang]
    if not arg and action=='stop' then sessions[p]=nil;return tell(p,text.stop) end
    if not arg and action=='status' then return show(p,session) end
    local event
    if not arg and startles[action] then event={op='startle',kind=action}
    elseif not arg and (action=='corn' or action=='office') then event={op=action}
    elseif action=='wait' or action=='rest' then
        local duration=decimal(arg)
        if not duration then return tell(p,text.delta) end
        event={op='tick',elapsed_s=duration,resting=action=='rest'}
    else return tell(p,usage) end
    local next_state,problem,fed=Recovery.apply(session.state,event)
    if not next_state then return tell(p,usage) end
    session.state=next_state
    if action=='corn' then
        tell(p,fed and text.corn or text.denied)
        -- The shared subtitle is an explicitly labeled original quote, not
        -- a camera measurement. Display only after an accepted practice feed.
        if fed then tell(p,text.cluck) end
    elseif action=='office' then tell(p,text.office) end
    return show(p,session)
end)
addEventHandler('onPlayerQuit',root,function() sessions[source]=nil end)
