-- Read-only Geopédia prepared DMI observations.
local W=GSA.originalWheelDmiReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function example(wet,slip,lock)
    return assert(W.observe_prepared({prepared_true_speed_m_s=10,prepared_scale_error=.005,
        requested_slip_fraction=slip,wet_road=wet,wet_lockup=lock,prepared_standard_normal_draw=0}))
end
addCommandHandler('gsawheeldmi',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsawheeldmi [en|pt]') end
    local dry,wet,lock=example(false,0,false),example(true,.20,false),example(true,.20,true)
    if lang=='pt' then
        tell(player,('Exemplo DMI: velocidade preparada 10 m/s, erro de escala +0,5%%, ruído zero. Seco: %.2f m/s; molhado, slip de 20%%: %.2f m/s.'):format(dry.measured_speed_m_s,wet.measured_speed_m_s))
        tell(player,('Sigma seco %.2f m/s; molhado %.2f m/s: variância 25 vezes maior, não sigma 25 vezes maior.'):format(dry.longitudinal_sigma_m_s,wet.longitudinal_sigma_m_s))
        tell(player,('Roda travada: %.2f m/s; isso não comprova uma parada.'):format(lock.measured_speed_m_s))
        tell(player,'Exemplos preparados; não acessa velocidade real, muda filtro, missão nem progresso.')
    else
        tell(player,('DMI example: prepared speed 10 m/s, +0.5%% scale error, zero noise. Dry: %.2f m/s; wet, 20%% slip: %.2f m/s.'):format(dry.measured_speed_m_s,wet.measured_speed_m_s))
        tell(player,('Dry sigma %.2f m/s; wet %.2f m/s: 25 times variance, not 25 times sigma.'):format(dry.longitudinal_sigma_m_s,wet.longitudinal_sigma_m_s))
        tell(player,('Locked wheel: %.2f m/s; this does not prove a stop.'):format(lock.measured_speed_m_s))
        tell(player,'Prepared examples; no live speed access, filter, mission or progress changes.')
    end
end)
