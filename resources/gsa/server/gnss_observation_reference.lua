-- Private read-only numerical lesson, no live GNSS or account data.
local G=GSA.originalGnssObservationReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function example(profile,openness,signal)
    return assert(G.observe_prepared({profile=profile,openness=openness,signal_available=signal,
        prepared_truth_enu_m={100,200,30},prepared_common_error_enu_m={.4,-.2,.1},
        prepared_local_multipath_enu_m={.3,.5,0},prepared_independent_normal_draws={1,-2,.5}}))
end
addCommandHandler('gsagnssobs',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsagnssobs [en|pt]') end
    local a=example('gnss_navigation',.8,true)
    local p=a.measured_enu_m
    local missing=example('gnss_navigation',.099,true)
    local fix=example('gnss_rtk_fix',1,true)
    if lang=='pt' then
        tell(player,('Navegação: abertura 0,80; DOP %.1f; sigma %.1f m. Observação ENU preparada: %.2f, %.2f, %.2f m.'):format(a.dop,a.independent_sigma_m,p[1],p[2],p[3]))
        tell(player,'Abertura 0,099: '..(missing.kind=='unavailable' and 'indisponível' or missing.kind)..'; posição e sigma ausentes.')
        tell(player,('Perfil RTK fix: sigma %.2f m a céu aberto; neste simulador elementar o estado é %s. Nome do perfil não comprova fix.'):format(fix.independent_sigma_m,fix.kind=='autonomous' and 'autônomo' or fix.kind))
        tell(player,'Exemplos preparados, não observações reais. Não muda regra RTK, filtro, missão ou progresso.')
    else
        tell(player,('Navigation: openness 0.80; DOP %.1f; sigma %.1f m. Prepared ENU observation: %.2f, %.2f, %.2f m.'):format(a.dop,a.independent_sigma_m,p[1],p[2],p[3]))
        tell(player,'Openness 0.099: '..missing.kind..'; position and sigma are missing.')
        tell(player,('RTK fix profile: sigma %.2f m in open sky; this elementary simulator still reports %s. Profile name is not proof of a fix.'):format(fix.independent_sigma_m,fix.kind))
        tell(player,'Prepared examples, not real observations. No RTK rule, filter, mission or progress changes.')
    end
end)
