-- Private prepared reading of original F16 nonviolent countermeasure examples.
local F=GSA.originalF16Reference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function percent(escort,disguise,broken,offpeak,authorization,calm)
    return math.floor(assert(F.attention({escort_active=escort,disguise_active=disguise,
        disguise_broken=broken,offpeak_active=offpeak,community_authorization_active=authorization,
        calm_protection_active=calm})).attention_gain_multiplier*100)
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
    if lang=='pt' then
        tell(player,'Contramedidas não violentas de São Datum.')
        tell(player,('Ganho de atenção: sem medidas %d%%; escolta %d%%; escolta + disfarce intacto + horário alternativo %d%% (piso).'):format(none,escort,three))
        tell(player,('Só disfarce rompido: %d%%. Autorização comunitária ativa: %d%%; proteção Cidade Calma: %d%%.'):format(broken,authorization,calm))
        tell(player,'A associação do bairro é a interlocutora legítima; não é uma facção. O nível de negociação deve atender à hostilidade, mesmo no modo Calmo.')
        tell(player,'Exemplos preparados. Não paga escolta, concede autorização, altera atenção registrada nem aprova levantamento.')
    else
        tell(player,'São Datum nonviolent countermeasures.')
        tell(player,('Attention gain: none %d%%; escort %d%%; escort + intact disguise + off-peak %d%% (floor).'):format(none,escort,three))
        tell(player,('Broken disguise alone: %d%%. Active community authorization: %d%%; Calm protection: %d%%.'):format(broken,authorization,calm))
        tell(player,'The neighborhood association is the legitimate counterpart, not a faction. Negotiation rank must meet hostility rank even in Calm.')
        tell(player,'Prepared examples only. No escort payment, authorization, recorded attention change or survey approval.')
    end
end)
