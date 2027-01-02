-- Live server-position encounter for the portable ordinary HIST-01 survey.
-- Two original Commerce spotters projected relative to the portable west
-- origin; private blips and optional local client-only character visuals.
local A,Story,J=GSA.story_survey,GSA.story,GSA.codec
local Model,Lens,Mud,Dog,Pigeon,Marathon=GSA.originalEarlySpotter,GSA.originalCityLensCleaningReference,GSA.originalMudPuddles,GSA.originalEarlyAlleyDogs,GSA.originalPigeonProximity,GSA.originalMarathonProximity
local Trio=GSA.originalTrioProximity
local H={}
GSA.story_spotter=H
local key,campaign_key='gsa.story.hist01.survey.v1','gsa.story.hist01.v1'
local sessions={}
local requests={}
local timer
local wrap,interval,max_gap=4294967296,250,500
local words={
    en={off='No active ordinary outdoor spotter route here. Calm City is unaffected.',
        armed='Spotter challenge enabled. Orange radar dots mark two fictional Commerce spotters. Keep moving, or clean your lens after an interruption.',
        warn='A faction spotter is warning you. Move away from the orange radar dot before your lens is obstructed.',
        flyer='A spotter obstructed your lens with a flyer. Retake affected photos after cleaning.',
        cleaned='Lens cleaned. Earlier contaminated photos remain unchanged.',
        clean='Cleaning requested. Stay stopped below 0.1 m/s for 3 seconds.',
        clear='Lens is clear.',fail='Spotter state not verified. Retry status before capture.',
        status='Lens obstruction %.0f%%; stopped cleaning %.1f/3 s; spotter cooldown %.1f s.',
        usage='Use /gsastoryspotters on|status|clean [en|pt].'},
    pt={off='Não há rota externa comum de olheiros ativa aqui. Cidade Calma não é afetada.',
        armed='Desafio de olheiros ativado. Pontos laranja no radar marcam dois olheiros fictícios do Comércio. Afaste-se ou limpe a lente após uma interrupção.',
        warn='Um olheiro está alertando você. Afaste-se do ponto laranja antes que a lente seja obstruída.',
        flyer='Um olheiro obstruiu a lente com um panfleto. Recolete as fotos afetadas após limpar.',
        cleaned='Lente limpa. Fotos contaminadas anteriores permanecem inalteradas.',
        clean='Limpeza solicitada. Fique parado abaixo de 0,1 m/s por 3 segundos.',
        clear='Lente limpa.',fail='Estado dos olheiros não verificado. Consulte o estado antes de fotografar.',
        status='Obstrução da lente %.0f%%; limpeza parada %.1f/3 s; espera dos olheiros %.1f s.',
        usage='Use /gsastoryspotters on|status|clean [en|pt].'}
}
local mud_words={
    en={off='No active ordinary portable handcart route.',armed='Dry handcart mud rehearsal enabled. Brown radar dots mark two original Commerce puddles. Slow below 1.25 m/s to avoid splashing.',
        splash='Mud splashed your lens. Retake affected photos after cleaning.',disabled='Mud rehearsal disabled; lens condition is unchanged.',on_label='on',off_label='off',status='Mud rehearsal %s; shared cooldown %.1f s.',usage='Use /gsastorymud on|off|status [en|pt].'},
    pt={off='Não há rota comum portátil de carrinho ativa.',armed='Ensaio de lama com carrinho em tempo seco ativado. Pontos marrons marcam duas poças originais do Comércio. Reduza a menos de 1,25 m/s.',
        splash='Lama respingou na lente. Recolete as fotos afetadas após limpar.',disabled='Ensaio de lama desativado; a condição da lente não mudou.',on_label='ativado',off_label='desativado',status='Ensaio de lama %s; espera compartilhada %.1f s.',usage='Use /gsastorymud on|off|status [en|pt].'}
}
local dog_words={
    en={off='No active ordinary portable handcart route.',armed='Street-dog radar rehearsal enabled. The purple dot marks the original Commerce dog. Move away when warned.',
        warning='Street dog warning. Walk away from the purple dot.',contact='Street dog contact: modeled 1.2 s stumble. Native movement and captures are unchanged.',
        disabled='Street-dog rehearsal disabled.',treated='Dog calmed; previous photos and already-applied effects remain unchanged.',inactive='No active street dog to calm.',status='Street-dog rehearsal %s; chase %.1f s; cooldown %.1f s.',on_label='on',off_label='off',
        usage='Use /gsastorydog on|off|status|treat [en|pt].'},
    pt={off='Não há rota comum portátil de carrinho ativa.',armed='Ensaio de cão de rua no radar ativado. O ponto roxo marca o cão original do Comércio. Afaste-se ao receber o aviso.',
        warning='Aviso de cão de rua. Afaste-se do ponto roxo.',contact='Contato com cão: tropeço modelado de 1,2 s. Movimento nativo e capturas não mudaram.',
        disabled='Ensaio de cão de rua desativado.',treated='Cão acalmado; fotos anteriores e efeitos já aplicados não mudaram.',inactive='Não há cão ativo para acalmar.',status='Ensaio de cão %s; perseguição %.1f s; espera %.1f s.',on_label='ativado',off_label='desativado',
        usage='Use /gsastorydog on|off|status|treat [en|pt].'}
}
local pigeon_words={
    en={off='No active ordinary portable handcart route.',armed='Pigeon-flock rehearsal started for 35 physical seconds. A private blue radar dot follows the original south-corridor flock. Move away before sustained proximity.',
        splash='Pigeons splattered your lens. Review affected photos and clean if needed.',disabled='Pigeon rehearsal stopped; lens condition is unchanged.',already='Pigeon rehearsal already active.',
        status='Pigeon rehearsal %.1f s remaining; dwell %.2f s; cooldown %.2f s.',usage='Use /gsastorypigeons start|off|status [en|pt].'},
    pt={off='Não há rota comum portátil de carrinho ativa.',armed='Ensaio de pombos iniciado por 35 segundos físicos. O ponto azul privado segue o bando no corredor sul original. Afaste-se antes de permanecer perto.',
        splash='Pombos respingaram na lente. Revise as fotos afetadas e limpe se necessário.',disabled='Ensaio de pombos encerrado; a condição da lente não mudou.',already='Ensaio de pombos já ativo.',
        status='Ensaio de pombos: %.1f s restantes; proximidade %.2f s; espera %.2f s.',usage='Use /gsastorypigeons start|off|status [en|pt].'}
}
local marathon_words={
    en={off='No active ordinary portable handcart route.',armed='Street-marathon radar rehearsal started. Green marker follows the original source path at a nominal 60-tick/s rehearsal clock. This does not change native controls or capture.',
        approach='Near the marathon: original portable throttle cap 35%. Native controls unchanged.',dog='Dog stumble takes precedence: original throttle cap 25%, brake floor 40%. Native controls unchanged.',
        disabled='Marathon rehearsal stopped.',already='Marathon rehearsal already active.',status='Marathon rehearsal %.1f s remaining; last modeled full-throttle command %.0f%%.',
        usage='Use /gsastorymarathon start|off|status [en|pt].'},
    pt={off='Não há rota comum portátil de carrinho ativa.',armed='Ensaio de maratona iniciado. Marcador verde segue o percurso original em relógio de ensaio nominal de 60 ticks/s. Não altera controles nativos nem capturas.',
        approach='Próximo à maratona: limite original de aceleração portátil 35%. Controles nativos inalterados.',dog='Tropeço do cão tem prioridade: limite de aceleração 25%, freio mínimo 40%. Controles nativos inalterados.',
        disabled='Ensaio de maratona encerrado.',already='Ensaio de maratona já ativo.',status='Ensaio de maratona: %.1f s restantes; último comando de aceleração modelado %.0f%%.',
        usage='Use /gsastorymarathon start|off|status [en|pt].'}
}
local trio_words={
    en={off='No active ordinary portable handcart route.',armed='Trio Elétrico radar rehearsal started. A private yellow marker follows the original truck path; the horn and Gimbalina stress are modeled only.',
        horn='Trio Elétrico horn: modeled Gimbalina stress %.0f/100. Native motion, audio and captures unchanged.',
        disabled='Trio rehearsal stopped; modeled stress and cooldown unchanged.',already='Trio rehearsal already active.',
        status='Trio rehearsal %.1f s remaining; modeled stress %.0f/100; horn cooldown %.2f s.',
        usage='Use /gsastorytrio start|off|status [en|pt].'},
    pt={off='Não há rota comum portátil de carrinho ativa.',armed='Ensaio de Trio Elétrico iniciado. O marcador amarelo privado segue o caminhão original; buzina e estresse da Gimbalina são apenas modelados.',
        horn='Buzina do Trio Elétrico: estresse modelado da Gimbalina %.0f/100. Movimento, áudio e capturas nativos inalterados.',
        disabled='Ensaio do Trio encerrado; estresse e espera modelados inalterados.',already='Ensaio do Trio já ativo.',
        status='Ensaio do Trio: %.1f s restantes; estresse modelado %.0f/100; espera da buzina %.2f s.',
        usage='Use /gsastorytrio start|off|status [en|pt].'}
}
local function tell(p,text)outputChatBox('[GSA Spotters] '..text,p,255,185,110)end
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function owner(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local function hide_pigeon(s)
    if s.pigeon_blip and isElement(s.pigeon_blip) then destroyElement(s.pigeon_blip) end
    s.pigeon_blip=nil;s.pigeon_display=nil
end
local function stop_pigeon(s)
    s.pigeon_remaining=0;s.pigeon_observed=false;s.pigeon_near=false
    if s.pigeon then s.pigeon.dwell=0 end
    hide_pigeon(s)
end
local function hide_marathon(s)
    if s.marathon_blip and isElement(s.marathon_blip) then destroyElement(s.marathon_blip) end
    s.marathon_blip=nil;s.marathon_display=nil
end
local function stop_marathon(s)
    s.marathon_remaining=0;s.marathon_clock=0;s.marathon_center=nil;s.marathon_reason=nil;s.marathon_cap=1;s.marathon_observed=false
    hide_marathon(s)
end
local function hide_trio(s)
    if s.trio_blip and isElement(s.trio_blip) then destroyElement(s.trio_blip) end
    s.trio_blip=nil;s.trio_display=nil
end
local function stop_trio(s)
    s.trio_remaining=0;s.trio_clock=0;s.trio_observed=false
    hide_trio(s)
end
local function hide(s)
    hide_trio(s)
    hide_marathon(s)
    hide_pigeon(s)
    if s.visual_sent and isElement(s.player) then
        triggerClientEvent(s.player,'gsa:spotterVisualSites',resourceRoot,{active=false})
    end
    s.visual_sent=false
    for _,b in ipairs(s.blips) do if isElement(b) then destroyElement(b) end end
    s.blips={}
    for _,b in ipairs(s.mud_blips or {}) do if isElement(b) then destroyElement(b) end end
    s.mud_blips={}
    if s.dog_blip and isElement(s.dog_blip) then destroyElement(s.dog_blip) end
    s.dog_blip=nil;s.dog_display=nil
end
local function clear(player)
    local s=sessions[player]
    if not s then return end
    sessions[player]=nil
    hide(s)
end
local function suspend(player)
    local s=sessions[player]
    if not s then return end
    hide(s)
    -- Scoped interaction stops immediately; transient timers are retained
    -- and decay without spawning any events while the player is away.
    s.near,s.stopped=false,false
    s.lens.cleaning_seconds=0
    s.dog_observed=false
    stop_pigeon(s)
    stop_marathon(s);stop_trio(s);s.dog_stumble_ref=0
    if s.dogs then s.dogs=Dog.step(s.dogs,{position={500020,7399993,100},dt_s=0,mode="Handcart",protected=true,fled=false}) end
end
local function scope(player,field)
    return not isPedDead(player) and not getPedOccupiedVehicle(player) and field.interior==0
        and getElementInterior(player)==0 and getElementDimension(player)==field.dimension
end
local function still(player,snapshot,scope_required)
    return owner(player)==snapshot.account
        and (scope_required==false or scope(player,snapshot.field)) and owner(player)==snapshot.account
        and getAccountData(snapshot.account,campaign_key)==snapshot.campaign_raw
        and getAccountData(snapshot.account,key)==snapshot.raw and owner(player)==snapshot.account
end
local function snapshot(player,scope_required)
    local campaign,account,_,_,campaign_raw=Story.load(player,'HIST-01')
    if not campaign or campaign.state~='active' or campaign.variant~='ordinary'
        or type(campaign_raw)~='string' or owner(player)~=account then return nil end
    local raw=getAccountData(account,key)
    if type(raw)~='string' then return nil end
    local s=sessions[player]
    local field
    if s and s.account==account and s.raw==raw then field=s.field
    else
        local ok
        ok,field=pcall(function()return A.restore(J.decode(raw))end)
        if not ok then return nil end
    end
    local result={account=account,campaign_raw=campaign_raw,raw=raw,field=field}
    if not still(player,result,scope_required) then return nil end
    return result
end
local function save(player,prior,field)
    local bytes=J.encode(field)
    if not still(player,prior) or setAccountData(prior.account,key,bytes)~=true
        or getAccountData(prior.account,key)~=bytes or owner(player)~=prior.account
        or getAccountData(prior.account,campaign_key)~=prior.campaign_raw
        or owner(player)~=prior.account then return false end
    prior.raw,prior.field=bytes,field
    return true
end
local function site_signature(field)
    return J.encode({field.anchor,field.dimension,field.interior})
end
local function mapped(field)
    local spots={}
    for i,r in ipairs(Model.positions()) do
        if i<=2 then
            -- Align original first facade center (500020,7400005,101)
            -- with the MTA first virtual target (0,12,1) relative to
            -- the saved anchor. Not a native São Datum map claim.
            spots[#spots+1]={id=r.id,position={
                field.anchor[1]+(r.position[1]-500020),
                field.anchor[2]+(r.position[2]-7399993),
                field.anchor[3]+(r.position[3]-100)}}
        end
    end
    return spots
end
local function publish_visual(player,s,prior)
    if not still(player,prior) then return false end
    if not s.visual_sent then
        local sites={}
        for _,sp in ipairs(s.spots) do
            sites[#sites+1]={id=sp.id,position={sp.position[1],sp.position[2],sp.position[3]}}
        end
        s.visual_sent=triggerClientEvent(player,'gsa:spotterVisualSites',resourceRoot,
            {active=true,dimension=prior.field.dimension,sites=sites})==true
    end
    -- Local art is optional; never let a failed presentation change
    -- collection, lens, money or custody.
    return still(player,prior)
end
local function show_blips(player,s,prior)
    local intact=#s.blips==#s.spots
    for _,b in ipairs(s.blips) do if not isElement(b) then intact=false end end
    if intact then return publish_visual(player,s,prior) end
    hide(s)
    for _,sp in ipairs(s.spots) do
        local p=sp.position
        local b=createBlip(p[1],p[2],p[3],0,2,255,136,38,255,0,100,player)
        if not b or not setElementDimension(b,prior.field.dimension) then
            if b and isElement(b) then destroyElement(b) end
            hide(s)
            return false
        end
        s.blips[#s.blips+1]=b
    end
    return publish_visual(player,s,prior)
end
-- Optional dry portable handcart practice only. Original ENU positions
-- are mapped to the same fictional portable anchor, not to stock SA.
local function mapped_mud(field)
    local spots={}
    for i,p in ipairs(Mud.positions()) do
        if i<=2 then spots[#spots+1]={field.anchor[1]+(p[1]-500020),
            field.anchor[2]+(p[2]-7399993),field.anchor[3]+(p[3]-100)} end
    end
    return spots
end
local function show_mud_blips(player,s,prior)
    if not s.mud_enabled then return true end
    local intact=#s.mud_blips==#s.mud_sites
    for _,b in ipairs(s.mud_blips) do if not isElement(b) then intact=false end end
    if intact then return still(player,prior) end
    for _,b in ipairs(s.mud_blips) do if isElement(b) then destroyElement(b) end end
    s.mud_blips={}
    for _,p in ipairs(s.mud_sites) do
        local b=createBlip(p[1],p[2],p[3],0,2,127,85,44,255,0,100,player)
        if not b or not setElementDimension(b,prior.field.dimension) then
            if b and isElement(b) then destroyElement(b) end
            return false
        end
        s.mud_blips[#s.mud_blips+1]=b
    end
    return still(player,prior)
end
-- One original Commerce dog is within the portable HIST-01 scene.
-- The remaining original anchors stay outside this rehearsal's scope.
local function dog_position(field,dog)
    return {field.anchor[1]+(dog.position[1]-500020),field.anchor[2]+(dog.position[2]-7399993),
        field.anchor[3]+(dog.position[3]-100)}
end
local function show_dog_blip(player,s,prior)
    if not s.dog_enabled then return true end
    if not still(player,prior) or not s.dogs then return false end
    local p=dog_position(prior.field,s.dogs[1])
    if not s.dog_blip or not isElement(s.dog_blip) then
        local b=createBlip(p[1],p[2],p[3],0,2,158,100,210,255,0,100,player)
        if not b or not setElementDimension(b,prior.field.dimension) then
            if b and isElement(b) then destroyElement(b) end
            return false
        end
        s.dog_blip=b
    elseif not s.dog_display or s.dog_display[1]~=p[1] or s.dog_display[2]~=p[2] or s.dog_display[3]~=p[3] then
        if setElementPosition(s.dog_blip,p[1],p[2],p[3])~=true then return false end
    end
    s.dog_display=p
    return still(player,prior)
end
local function advance_dog(s,prior,position,dt)
    if not s.dog_enabled then return s.dogs,nil end
    local dx,dy,dz=position[1]-prior.field.anchor[1],position[2]-prior.field.anchor[2],position[3]-prior.field.anchor[3]
    -- Portable route bounds prevent the other two original dogs from
    -- activating at unrelated stock-map locations. No synthetic terrain.
    local in_route=dx>=-10 and dx<=200 and dy>=-10 and dy<=25 and math.abs(dz)<=3
    local original={500020+dx,7399993+dy,100+dz}
    local model,events=Dog.step(s.dogs,{position=original,dt_s=in_route and not s.dog_observed and 0 or dt,
        mode='Handcart',protected=not in_route,fled=false})
    s.dog_observed=in_route
    return model,events and events[1]
end
-- Only the modeled south corridor is part of this portable Commerce
-- rehearsal. Source ENU offsets are translated to the verified site.
local function pigeon_position(field,position)
    local dx,dy,dz=position[1]-field.anchor[1],position[2]-field.anchor[2],position[3]-field.anchor[3]
    if dx< -10 or dx>200 or dy< -10 or dy>25 or math.abs(dz)>3 then return nil end
    return {500020+dx,7399993+dy,100+dz}
end
local function show_pigeon(player,s,prior,flock)
    if not flock or s.pigeon_remaining<=0 then hide_pigeon(s);return still(player,prior) end
    if not still(player,prior) then return false end
    local p={prior.field.anchor[1]+flock[1]-500020,prior.field.anchor[2]+flock[2]-7399993,prior.field.anchor[3]+flock[3]-100}
    if not s.pigeon_blip or not isElement(s.pigeon_blip) then
        local b=createBlip(p[1],p[2],p[3],0,2,66,162,221,255,0,100,player)
        if not b or not setElementDimension(b,prior.field.dimension) then
            if b and isElement(b) then destroyElement(b) end
            return false
        end
        s.pigeon_blip=b
    elseif not s.pigeon_display or s.pigeon_display[1]~=p[1] or s.pigeon_display[2]~=p[2] or s.pigeon_display[3]~=p[3] then
        if setElementPosition(s.pigeon_blip,p[1],p[2],p[3])~=true then return false end
    end
    s.pigeon_display=p
    return still(player,prior)
end
local function advance_pigeon(s,prior,position,dt)
    local original=pigeon_position(prior.field,position)
    -- No unobserved dwell or invented duration across the first sample.
    local elapsed=(s.pigeon_observed or s.pigeon_remaining<=0) and dt or 0
    local remaining=math.max(0,s.pigeon_remaining-elapsed)
    local active=remaining>0 and original~=nil
    local target=active and Pigeon.flock(original) or nil
    local near=target and ((original[1]-target[1])^2+(original[2]-target[2])^2<=5.5^2) or false
    -- On a newly observed entrance, do not credit the preceding unknown
    -- movement as dwell; the physical cooldown still advances normally.
    local new_entry=near and not s.pigeon_near and s.pigeon.cooldown<=0
    local state,trigger,flock=Pigeon.step(s.pigeon,{position=original or {500020,7399993,100},
        dt_s=new_entry and 0 or elapsed,event=active and 'pigeon' or nil,visible=active,calm=not active,smoke=false})
    if not state then return nil end
    return state,remaining,trigger,flock,near
end
local function show_marathon(player,s,prior,center)
    if not center or s.marathon_remaining<=0 then hide_marathon(s);return still(player,prior) end
    if not still(player,prior) then return false end
    local p={prior.field.anchor[1]+center[1]-500020,prior.field.anchor[2]+center[2]-7399993,prior.field.anchor[3]+center[3]-100}
    if not s.marathon_blip or not isElement(s.marathon_blip) then
        local b=createBlip(p[1],p[2],p[3],0,2,83,189,112,255,0,100,player)
        if not b or not setElementDimension(b,prior.field.dimension) then
            if b and isElement(b) then destroyElement(b) end
            return false
        end
        s.marathon_blip=b
    elseif not s.marathon_display or s.marathon_display[1]~=p[1] or s.marathon_display[2]~=p[2] or s.marathon_display[3]~=p[3] then
        if setElementPosition(s.marathon_blip,p[1],p[2],p[3])~=true then return false end
    end
    s.marathon_display=p
    return still(player,prior)
end
local function advance_marathon(player,s,prior,position,dt)
    if s.marathon_remaining<=0 then return true end
    local original=pigeon_position(prior.field,position)
    local cap,reason={1,0,0,false},nil
    -- Full-throttle hypothetical portable command, not native control.
    -- Compare to the preceding centre before evaluating the new source tick.
    if original then cap,reason=Marathon.control('Handcart',original,s.marathon_center,s.dog_stumble_ref,{1,0,0,false}) end
    if not cap then return false end
    if not still(player,prior) then return false end
    local old_reason=s.marathon_reason
    s.marathon_cap,s.marathon_reason=cap[1],reason
    s.marathon_clock=s.marathon_clock+(s.marathon_observed and dt or 0)
    s.marathon_observed=true
    s.marathon_remaining=math.max(0,35-s.marathon_clock)
    if s.marathon_remaining<=0 then stop_marathon(s);return still(player,prior) end
    local center,ok=Marathon.center(math.floor(s.marathon_clock*60+.5),original or {500020,7399993,100},
        original and 'marathon' or nil,original~=nil,not original,s.marathon_center,false)
    if not ok then return false end
    s.marathon_center=center
    if not show_marathon(player,s,prior,center) then return false end
    if reason and reason~=old_reason then
        local w=marathon_words[s.marathon_lang or s.lang]
        tell(player,reason=='dog' and w.dog or w.approach)
    end
    return true
end
local function show_trio(player,s,prior,center)
    if not center or s.trio_remaining<=0 then hide_trio(s);return still(player,prior) end
    if not still(player,prior) then return false end
    local p={prior.field.anchor[1]+center[1]-500020,prior.field.anchor[2]+center[2]-7399993,prior.field.anchor[3]+center[3]-100}
    if not s.trio_blip or not isElement(s.trio_blip) then
        local b=createBlip(p[1],p[2],p[3],0,2,232,190,53,255,0,100,player)
        if not b or not setElementDimension(b,prior.field.dimension) then
            if b and isElement(b) then destroyElement(b) end
            return false
        end
        s.trio_blip=b
    elseif not s.trio_display or s.trio_display[1]~=p[1] or s.trio_display[2]~=p[2] or s.trio_display[3]~=p[3] then
        if setElementPosition(s.trio_blip,p[1],p[2],p[3])~=true then return false end
    end
    s.trio_display=p
    return still(player,prior)
end
local function advance_trio(player,s,prior,position,dt)
    if s.trio_remaining<=0 then
        s.trio_cooldown=math.max(0,s.trio_cooldown-dt)
        return true
    end
    local original=pigeon_position(prior.field,position)
    local elapsed=s.trio_observed and dt or 0
    s.trio_observed=true
    s.trio_clock=s.trio_clock+elapsed
    s.trio_remaining=math.max(0,35-s.trio_clock)
    local active=s.trio_remaining>0 and original~=nil
    local out=Trio.advance(math.floor(s.trio_clock*60+.5),original or {500020,7399993,100},
        active and 'trio' or nil,active,not active,false,elapsed,s.trio_cooldown,s.trio_stress,false)
    if not out or not still(player,prior) then return false end
    s.trio_cooldown,s.trio_stress=out.cooldown,out.stress
    if s.trio_remaining<=0 then stop_trio(s);return still(player,prior) end
    if not show_trio(player,s,prior,out.center) then return false end
    if out.horn then
        local w=trio_words[s.trio_lang or s.lang]
        tell(player,w.horn:format(out.stress))
    end
    return true
end
local function attach(player,prior,lang)
    if not timer or not isTimer(timer) then return nil end
    local existing=sessions[player]
    local signature=site_signature(prior.field)
    if existing and existing.account==prior.account and existing.signature==signature then
        if lang then existing.lang=lang end
        existing.raw,existing.field=prior.raw,prior.field
        if existing.lens.obstruction~=prior.field.lens_obstruction then
            existing.lens=Lens.initial(prior.field.lens_obstruction)
            existing.last=getTickCount()%wrap
            existing.stopped=false
        end
        if not show_blips(player,existing,prior) or not show_mud_blips(player,existing,prior) or not show_dog_blip(player,existing,prior) then clear(player);return nil end
        return existing
    end
    clear(player)
    local s={player=player,visual_sent=false,account=prior.account,signature=signature,raw=prior.raw,field=prior.field,
        model=Model.new(),lens=Lens.initial(prior.field.lens_obstruction),last=getTickCount()%wrap,
        stopped=false,near=false,spots=mapped(prior.field),blips={},lang=lang or 'en',mud=Mud.new(),
        mud_enabled=false,mud_sites=mapped_mud(prior.field),mud_blips={},dogs=Dog.new(),dog_enabled=false,dog_observed=false,pigeon=Pigeon.new(),pigeon_remaining=0,pigeon_observed=false,pigeon_near=false,marathon_remaining=0,marathon_clock=0,marathon_cap=1,marathon_observed=false,dog_stumble_ref=0,trio_remaining=0,trio_clock=0,trio_observed=false,trio_cooldown=0,trio_stress=0}
    if not s.lens then return nil end
    sessions[player]=s
    if not show_blips(player,s,prior) or not still(player,prior) then clear(player);return nil end
    return s
end
function H.resume(player)
    local prior=snapshot(player,false)
    if not prior or prior.field.spotter_challenge~=true then clear(player);return nil end
    if not scope(player,prior.field) then suspend(player);return nil end
    return attach(player,prior)
end
local function motion(player)
    local x,y,z=getElementPosition(player)
    local vx,vy,vz=getElementVelocity(player)
    if not (finite(x) and finite(y) and finite(z) and finite(vx) and finite(vy) and finite(vz)) then return nil end
    local velocity=50*math.sqrt(vx*vx+vy*vy+vz*vz)
    if not finite(velocity) then return nil end
    return {x,y,z},velocity
end
local function sample(player)
    local prior=snapshot(player,false)
    if not prior or prior.field.spotter_challenge~=true then clear(player);return end
    if not scope(player,prior.field) then
        local s=sessions[player]
        if not s or s.account~=prior.account or s.signature~=site_signature(prior.field) then clear(player);return end
        local now=getTickCount()%wrap
        local elapsed=(now-s.last)%wrap
        s.last=now
        suspend(player)
        local dt=elapsed<=max_gap and elapsed/1000 or 0
        s.model=Model.step(s.model,{position=prior.field.anchor,dt_s=dt,collecting=false,protected=true},s.spots)
        s.mud=Mud.step(s.mud,{position=prior.field.anchor,dt_s=dt,mode="OnFoot",speed_mps=0,raining=false},s.mud_sites)
        s.dogs=Dog.step(s.dogs,{position={500020,7399993,100},dt_s=dt,mode="Handcart",protected=true,fled=false})
        s.pigeon=Pigeon.step(s.pigeon,{position={500020,7399993,100},dt_s=dt,visible=false,calm=true,smoke=false})
        return
    end
    local s=attach(player,prior)
    if not s then return end
    local now=getTickCount()%wrap
    local elapsed=(now-s.last)%wrap
    s.last=now
    if elapsed==0 then return end
    local position,speed=motion(player)
    if not position or not still(player,prior) then clear(player);return end
    -- The original advances physical ticks. Never fabricate continuous
    -- eligibility, stopped time or an encounter over unobserved intervals.
    if elapsed>max_gap then
        s.model.attention,s.model.warning,s.model.active=0,false,nil
        s.lens.cleaning_seconds=0;s.near,s.stopped=false,false
        s.dog_observed=false;s.dogs=Dog.step(s.dogs,{position={500020,7399993,100},dt_s=0,mode="Handcart",protected=true,fled=false})
        stop_pigeon(s);stop_marathon(s);stop_trio(s);s.dog_stumble_ref=0
        if not show_dog_blip(player,s,prior) then clear(player) end
        return
    end
    local dt=elapsed/1000
    local near=Model.nearest(position,s.spots)~=nil
    -- First observed entry starts at zero: don't count travel into range
    -- or a moving-to-stopped transition before the first qualifying sample.
    local eligible=near and s.near
    local next,events=Model.step(s.model,{position=position,dt_s=dt,collecting=eligible,protected=false},s.spots)
    local lens=s.lens
    if events.flyer then lens=Lens.apply(lens,{operation='splatter',event='flyer'}) end
    local mud_state,splash=s.mud,false
    if s.mud_enabled then
        -- Host player walks as the portable handcart operator by explicit
        -- opt-in; this is not a native OnFoot or wet-weather mechanic.
        mud_state,splash=Mud.step(s.mud,{position=position,dt_s=dt,mode='Handcart',
            speed_mps=speed,raining=false},s.mud_sites)
        if not mud_state then clear(player);return end
        if splash then lens=Lens.apply(lens,{operation='splatter',event='mud'}) end
    end
    local dogs,dog_event=advance_dog(s,prior,position,dt)
    if not dogs then clear(player);return end
    local pigeon,remaining,pigeon_splash,flock,pigeon_near=advance_pigeon(s,prior,position,dt)
    if not pigeon then clear(player);return end
    if pigeon_splash then lens=Lens.apply(lens,{operation='splatter',event='pigeon'}) end
    local stopped=speed<.1
    -- The original cleaning exclusion is a bomb warning, not the early
    -- flyer warning. This first encounter has no bomb or F16 coordinator.
    local cleaned
    lens,cleaned=Lens.apply(lens,{operation='tick',dt_s=dt,speed_mps=stopped and s.stopped and not events.flyer and not splash and not pigeon_splash and speed or 1,held=false,warning=false})
    if not lens then clear(player);return end
    if lens.obstruction~=prior.field.lens_obstruction then
        local replacement=J.decode(prior.raw)
        replacement.lens_obstruction=lens.obstruction
        if not save(player,prior,replacement) then
            -- Never confirm an unverified splatter/clean or let a stale
            -- tick overwrite a shutter or transfer that committed first.
            clear(player)
            return
        end
    end
    if not still(player,prior) then clear(player);return end
    if not advance_marathon(player,s,prior,position,dt) or not advance_trio(player,s,prior,position,dt) then clear(player);return end
    s.dog_stumble_ref=math.max(0,s.dog_stumble_ref-dt)
    if dog_event and dog_event.contact then s.dog_stumble_ref=1.2 end
    s.raw,s.field,s.model,s.lens,s.near,s.stopped,s.mud=prior.raw,prior.field,next,lens,near,stopped,mud_state
    s.dogs=dogs
    s.pigeon,s.pigeon_remaining,s.pigeon_observed,s.pigeon_near=pigeon,remaining,true,pigeon_near
    if not show_dog_blip(player,s,prior) or not show_pigeon(player,s,prior,flock) then clear(player);return end
    if pigeon_splash then tell(player,pigeon_words[s.pigeon_lang or s.lang].splash) end
    if dog_event and dog_event.warning then tell(player,dog_words[s.dog_lang or s.lang].warning) end
    if dog_event and dog_event.contact then tell(player,dog_words[s.dog_lang or s.lang].contact) end
    if events.warning then tell(player,words[s.lang].warn) end
    if events.flyer then tell(player,words[s.lang].flyer) end
    if splash then tell(player,mud_words[s.mud_lang or s.lang].splash) end
    if cleaned then tell(player,words[s.lang].cleaned) end
end
-- Server-only acquisition hook: immutable per-frame obstruction is copied
-- from this exact committed field, never client input or a future lens state.
function H.capture_obstruction(player,account,field,raw)
    local prior=snapshot(player)
    if not prior or prior.account~=account or prior.raw~=raw
        or prior.field.lens_obstruction~=field.lens_obstruction or field.spotter_challenge~=true then return nil end
    local s=attach(player,prior)
    if not s or not still(player,prior) then return nil end
    return prior.field.lens_obstruction
end
-- New ordinary outdoor sites participate automatically. A legacy portable
-- site keeps its original behavior until explicit opt-in or relocation.
function H.configure_site(field,variant,old)
    if variant=='ordinary' and field.interior==0 then
        field.schema_version=2
        field.spotter_challenge=true
        field.lens_obstruction=old and old.spotter_challenge and old.lens_obstruction or 0
    end
end
addCommandHandler('gsastoryspotters',function(player,_,action,lang,extra)
    lang=lang or 'en'
    if not owner(player) then return end
    if extra or not words[lang] or (action~='on' and action~='status' and action~='clean') then return tell(player,words.en.usage) end
    local prior=snapshot(player)
    if not prior then return tell(player,words[lang].off) end
    if prior.field.spotter_challenge~=true then
        if action~='on' then return tell(player,words[lang].off) end
        local replacement=J.decode(prior.raw)
        H.configure_site(replacement,'ordinary')
        if not save(player,prior,replacement) then return tell(player,words[lang].fail) end
    end
    local s=attach(player,prior,lang)
    if not s then return tell(player,words[lang].fail) end
    if action=='on' then return tell(player,words[lang].armed) end
    if action=='clean' then
        if s.lens.obstruction<=0 then return tell(player,words[lang].clear) end
        s.lens=Lens.apply(s.lens,{operation='request'})
        s.stopped=false
        return tell(player,words[lang].clean)
    end
    tell(player,words[lang].status:format(100*s.lens.obstruction,s.lens.cleaning_seconds,s.model.cooldown))
end)
addCommandHandler('gsastorymud',function(player,_,action,lang,extra)
    lang=lang or 'en'
    if not owner(player) then return end
    if extra or not mud_words[lang] or (action~='on' and action~='off' and action~='status') then return tell(player,mud_words.en.usage) end
    local prior=snapshot(player)
    if not prior or prior.field.spotter_challenge~=true then return tell(player,mud_words[lang].off) end
    local s=attach(player,prior)
    if not s then return tell(player,mud_words[lang].off) end
    s.mud_lang=lang
    if action=='on' then
        s.mud_enabled=true
        if not show_mud_blips(player,s,prior) then clear(player);return tell(player,mud_words[lang].off) end
        return tell(player,mud_words[lang].armed)
    end
    if action=='off' then
        s.mud_enabled=false
        for _,b in ipairs(s.mud_blips) do if isElement(b) then destroyElement(b) end end
        s.mud_blips={}
        return tell(player,mud_words[lang].disabled)
    end
    tell(player,mud_words[lang].status:format(s.mud_enabled and mud_words[lang].on_label or mud_words[lang].off_label,s.mud.cooldown))
end)
addCommandHandler('gsastorydog',function(player,_,action,lang,extra)
    lang=lang or 'en'
    if not owner(player) then return end
    if extra or not dog_words[lang] or (action~='on' and action~='off' and action~='status' and action~='treat') then return tell(player,dog_words.en.usage) end
    local prior=snapshot(player)
    if not prior or prior.field.spotter_challenge~=true then return tell(player,dog_words[lang].off) end
    local s=attach(player,prior)
    if not s then return tell(player,dog_words[lang].off) end
    s.dog_lang=lang
    if action=='on' then
        if not s.dog_enabled then s.dog_enabled=true;s.dog_observed=false end
        if not show_dog_blip(player,s,prior) then clear(player);return tell(player,dog_words[lang].off) end
        return tell(player,dog_words[lang].armed)
    end
    if action=='off' then
        s.dog_enabled=false;s.dog_observed=false
        s.dogs=Dog.step(s.dogs,{position={500020,7399993,100},dt_s=0,mode='Handcart',protected=true,fled=false})
        if s.dog_blip and isElement(s.dog_blip) then destroyElement(s.dog_blip) end
        s.dog_blip=nil;s.dog_display=nil
        return tell(player,dog_words[lang].disabled)
    end
    if action=='treat' then
        if not s.dog_enabled then return tell(player,dog_words[lang].inactive) end
        local dogs,handled=Dog.pacify(s.dogs)
        if not dogs then clear(player);return end
        if not handled then return tell(player,dog_words[lang].inactive) end
        if not still(player,prior) then clear(player);return end
        s.dogs=dogs
        if not show_dog_blip(player,s,prior) then clear(player);return end
        return tell(player,dog_words[lang].treated)
    end
    local dog=s.dogs[1]
    tell(player,dog_words[lang].status:format(s.dog_enabled and dog_words[lang].on_label or dog_words[lang].off_label,dog.active and dog.elapsed or 0,dog.cooldown))
end)
addCommandHandler('gsastorypigeons',function(player,_,action,lang,extra)
    lang=lang or 'en'
    if not owner(player) then return end
    if extra or not pigeon_words[lang] or (action~='start' and action~='off' and action~='status') then return tell(player,pigeon_words.en.usage) end
    local prior=snapshot(player)
    if not prior or prior.field.spotter_challenge~=true then return tell(player,pigeon_words[lang].off) end
    local s=attach(player,prior)
    if not s then return tell(player,pigeon_words[lang].off) end
    s.pigeon_lang=lang
    if action=='off' then stop_pigeon(s);return tell(player,pigeon_words[lang].disabled) end
    if action=='start' then
        if s.pigeon_remaining>0 then return tell(player,pigeon_words[lang].already) end
        local position=motion(player)
        local original=position and pigeon_position(prior.field,position)
        if not original or not still(player,prior) then return tell(player,pigeon_words[lang].off) end
        stop_trio(s)
        s.pigeon_remaining,s.pigeon_observed,s.pigeon_near=35,false,false
        s.pigeon.dwell=0
        if not show_pigeon(player,s,prior,Pigeon.flock(original)) then clear(player);return end
        return tell(player,pigeon_words[lang].armed)
    end
    tell(player,pigeon_words[lang].status:format(s.pigeon_remaining,s.pigeon.dwell,s.pigeon.cooldown))
end)
addCommandHandler('gsastorymarathon',function(player,_,action,lang,extra)
    lang=lang or 'en'
    if not owner(player) then return end
    if extra or not marathon_words[lang] or (action~='start' and action~='off' and action~='status') then return tell(player,marathon_words.en.usage) end
    local prior=snapshot(player)
    if not prior or prior.field.spotter_challenge~=true then return tell(player,marathon_words[lang].off) end
    local s=attach(player,prior)
    if not s then return tell(player,marathon_words[lang].off) end
    s.marathon_lang=lang
    if action=='off' then stop_marathon(s);return tell(player,marathon_words[lang].disabled) end
    if action=='start' then
        if s.marathon_remaining>0 then return tell(player,marathon_words[lang].already) end
        local position=motion(player);local original=position and pigeon_position(prior.field,position)
        if not original or not still(player,prior) then return tell(player,marathon_words[lang].off) end
        stop_trio(s)
        s.marathon_remaining,s.marathon_clock,s.marathon_cap,s.marathon_observed=35,0,1,false
        s.marathon_reason=nil
        local center,ok=Marathon.center(0,original,'marathon',true,false,nil,false)
        if not ok then clear(player);return end
        s.marathon_center=center
        if not show_marathon(player,s,prior,center) then clear(player);return end
        return tell(player,marathon_words[lang].armed)
    end
    tell(player,marathon_words[lang].status:format(s.marathon_remaining,100*s.marathon_cap))
end)
addCommandHandler('gsastorytrio',function(player,_,action,lang,extra)
    lang=lang or 'en'
    if not owner(player) then return end
    if extra or not trio_words[lang] or (action~='start' and action~='off' and action~='status') then return tell(player,trio_words.en.usage) end
    local prior=snapshot(player)
    if not prior or prior.field.spotter_challenge~=true then return tell(player,trio_words[lang].off) end
    local s=attach(player,prior)
    if not s then return tell(player,trio_words[lang].off) end
    s.trio_lang=lang
    if action=='off' then stop_trio(s);return tell(player,trio_words[lang].disabled) end
    if action=='start' then
        if s.trio_remaining>0 then return tell(player,trio_words[lang].already) end
        local position=motion(player);local original=position and pigeon_position(prior.field,position)
        if not original or not still(player,prior) then return tell(player,trio_words[lang].off) end
        stop_pigeon(s);stop_marathon(s)
        s.trio_remaining,s.trio_clock,s.trio_observed=35,0,false
        local out=Trio.advance(0,original,'trio',true,false,false,0,s.trio_cooldown,s.trio_stress,false)
        if not out or not show_trio(player,s,prior,out.center) then clear(player);return end
        return tell(player,trio_words[lang].armed)
    end
    tell(player,trio_words[lang].status:format(s.trio_remaining,s.trio_stress,s.trio_cooldown))
end)
-- A starting/restarting client may request only its own optional view.
-- The implicit authenticated client is the only player identity used.
addEvent('gsa:spotterVisualRequest',true)
addEventHandler('gsa:spotterVisualRequest',resourceRoot,function()
    if source~=resourceRoot or not owner(client) then return end
    local now=getTickCount()%wrap
    if requests[client] and (now-requests[client])%wrap<1000 then return end
    requests[client]=now
    if sessions[client] then sessions[client].visual_sent=false end
    if not H.resume(client) then
        triggerClientEvent(client,'gsa:spotterVisualSites',resourceRoot,{active=false})
    end
end,false)
addEventHandler('onPlayerLogin',root,function() H.resume(source) end)
for _,event in ipairs({'onPlayerLogout','onPlayerQuit','onPlayerWasted'}) do
    addEventHandler(event,root,function() requests[source]=nil;clear(source) end)
end
for _,event in ipairs({'onElementDimensionChange','onElementInteriorChange','onPlayerVehicleEnter','onPlayerVehicleExit','onPlayerSpawn'}) do
    addEventHandler(event,root,function()
        if owner(source) then H.resume(source) end
    end)
end
addEventHandler('onResourceStart',resourceRoot,function()
    for _,player in ipairs(getElementsByType('player')) do H.resume(player) end
end)
addEventHandler('onResourceStop',resourceRoot,function()
    for player in pairs(sessions) do clear(player) end
end)
-- Timer only polls admitted sessions; legacy, Calm and idle players are not
-- scanned. Site setup, reconnect, status or first capture resumes a lease.
timer=setTimer(function()
    for player in pairs(sessions) do sample(player) end
end,interval,0)
