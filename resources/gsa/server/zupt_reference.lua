-- Read-only private Geopédia examples of the original stationary ZUPT predicate.
local Z=GSA.originalZuptReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function step(n,speed,gyro)
    return {count=n,dt_s=0.05,dmi_m_s=speed,gyro_rad_s={gyro,0,0},specific_force_m_s2={0,0,9.80665}}
end
addCommandHandler('gsazupt',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsazupt [en|pt]') end
    local t=assert(Z.sequence({step(39,0,0),step(1,0,0),step(1,.05,0),step(39,0,0),step(1,0,0)}))
    local skid=assert(Z.sequence({step(40,0,.02)}))[1]
    local function flag(r)
        if lang=='pt' then return r.triggered and 'sim' or 'não' end
        return r.triggered and 'yes' or 'no'
    end
    if lang=='pt' then
        tell(player,('ZUPT a 20 Hz: 39 amostras = %.2f s (%s); 40 = %.2f s (%s).'):format(t[1].duration_s,flag(t[1]),t[2].duration_s,flag(t[2])))
        tell(player,('Velocidade de 0,05 m/s reinicia o tempo: %.2f s. Mais 39 amostras: %s; a próxima: %s.'):format(t[3].duration_s,flag(t[4]),flag(t[5])))
        tell(player,'Roda travada com giro observado de 0,02 rad/s: ZUPT '..flag(skid)..'. Uma roda parada sozinha não comprova uma parada.')
        tell(player,'Exemplo preparado: restrição de velocidade, não posição absoluta. Não muda o filtro, a missão nem o progresso.')
    else
        tell(player,('ZUPT at 20 Hz: 39 samples = %.2f s (%s); 40 = %.2f s (%s).'):format(t[1].duration_s,flag(t[1]),t[2].duration_s,flag(t[2])))
        tell(player,('Speed of 0.05 m/s resets time: %.2f s. Next 39 samples: %s; the next one: %s.'):format(t[3].duration_s,flag(t[4]),flag(t[5])))
        tell(player,'Locked wheel with observed rotation 0.02 rad/s: ZUPT '..flag(skid)..'. A stopped wheel alone does not prove a stop.')
        tell(player,'Prepared example: a velocity constraint, not absolute position. Does not change filter, mission or progress.')
    end
end)
