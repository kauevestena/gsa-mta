-- Private prepared reading of original F16 nonviolent countermeasure examples.
local F=GSA.originalF16Reference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function percent(escort,disguise,broken,offpeak,authorization,calm)
    return math.floor(assert(F.attention({escort_active=escort,disguise_active=disguise,
        disguise_broken=broken,offpeak_active=offpeak,community_authorization_active=authorization,
        calm_protection_active=calm})).attention_gain_multiplier*100)
end

-- Replays the first five pinned shared projection samples in a fresh service.
-- No player-owned ledger, authorization state, or territory tracker is read.
local function score_example()
    local zone='zone_old_center_ring'
    local score=assert(GSA.originalCountermeasureScore.new({zone,'zone_old_center_marco'}))
    local function step(dt,escort,disguise,broken,offpeak,authorization)
        return assert(score.advance({zone=zone,dt_s=dt,active_capture=true,
            countermeasures={escort_active=escort,disguise_active=disguise,disguise_broken=broken,
                offpeak_active=offpeak,community_authorization_active=authorization,
                calm_protection_active=false}}))
    end
    local a=step(20,false,false,false,false,false)
    local b=step(8,true,false,false,false,false)
    local c=step(8,true,true,false,true,false)
    local d=step(4,false,true,true,false,false)
    local e=step(3,false,false,false,false,true)
    return a.zones[1].score,b.zones[1].score,c.zones[1].score,d.zones[1].score,e.zones[1].score,e.displayed_level
end

addCommandHandler('gsacountermeasure',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then
        return tell(player,'Usage: /gsacountermeasure [en|pt]')
    end
    local none=percent(false,false,false,false,false,false)
    local escort=percent(true,false,false,false,false,false)
    local three=percent(true,true,false,true,false,false)
    local broken=percent(false,true,true,false,false,false)
    local authorization=percent(false,false,false,false,true,false)
    local calm=percent(true,true,false,true,false,true)
    local a,b,c,d,e,level=score_example()
    if lang=='pt' then
        tell(player,'Contramedidas não violentas de São Datum.')
        tell(player,('Ganho de atenção: sem medidas %d%%; escolta %d%%; escolta + disfarce intacto + horário alternativo %d%% (piso).'):format(none,escort,three))
        tell(player,('Só disfarce rompido: %d%%. Autorização comunitária ativa: %d%%; proteção Cidade Calma: %d%%.'):format(broken,authorization,calm))
        tell(player,'A associação do bairro é a interlocutora legítima; não é uma facção. O nível de negociação deve atender à hostilidade, mesmo no modo Calmo.')
        tell(player,('Exemplo de pontuação: 20 s sem medidas = %d; +8 s com escolta = %d; +8 s com as três medidas = %d.'):format(a,b,c))
        tell(player,('+4 s com disfarce rompido = %d; +3 s com autorização = %d (nível %d). Supressão não zera a pontuação.'):format(d,e,level))
        tell(player,'Exemplos preparados. Não paga escolta, concede autorização, altera atenção registrada nem aprova levantamento.')
    else
        tell(player,'São Datum nonviolent countermeasures.')
        tell(player,('Attention gain: none %d%%; escort %d%%; escort + intact disguise + off-peak %d%% (floor).'):format(none,escort,three))
        tell(player,('Broken disguise alone: %d%%. Active community authorization: %d%%; Calm protection: %d%%.'):format(broken,authorization,calm))
        tell(player,'The neighborhood association is the legitimate counterpart, not a faction. Negotiation rank must meet hostility rank even in Calm.')
        tell(player,('Score example: 20 s without measures = %d; +8 s with escort = %d; +8 s with all three = %d.'):format(a,b,c))
        tell(player,('+4 s with broken disguise = %d; +3 s with authorization = %d (level %d). Suppression does not reset the score.'):format(d,e,level))
        tell(player,'Prepared examples only. No escort payment, authorization, recorded attention change or survey approval.')
    end
end)
