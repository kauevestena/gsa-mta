-- Private read-only Geopédia lesson. Does not generate particles, rays or rewards.
local R=GSA.originalLidarMaterialReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function pct(n,pt)
    local s=string.format('%.1f%%',n*100)
    return pt and (s:gsub('%.',',')) or s
end
addCommandHandler('gsalidarmaterial',function(player,_,material,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    local m=R.material(material or 'concrete')
    if not m or extra or (locale and not locales[locale:lower()]) then
        return tell(player,'Usage: /gsalidarmaterial [asphalt|concrete|metal|glass|water|vegetation] [en|pt]')
    end
    local pt=lang=='pt'
    tell(player,m.id..(pt and ' | probabilidade normal: ' or ' | normal return probability: ')..pct(m.normal_return_probability,pt)..(pt and ' | transmissão: ' or ' | transmission: ')..pct(m.transmission_factor,pt))
    tell(player,(pt and 'Incidência rasante: ' or 'Grazing incidence: ')..pct(R.probability(m.id,0,1),pt)..(pt and ' | energia residual de 40% a incidência normal: ' or ' | 40% residual energy at normal incidence: ')..pct(R.probability(m.id,1,.4),pt))
    tell(player,pt and 'Chuva simulada: alcance de 50 m reduzido a 40 m; taxa espúria 2%.' or 'Simulated rain: 50 m range reduced to 40 m; spurious rate 2%.')
    if m.id=='vegetation' then
        local e=R.vegetation_trace().expected_after_transmissions
        tell(player,(pt and 'Energia após transmissões: ' or 'Energy after transmissions: ')..pct(e[1],pt)..', '..pct(e[2],pt)..', '..pct(e[3],pt)..(pt and '; abaixo de 10%, para antes da quarta.' or '; below 10%, stop before the fourth.'))
    end
    tell(player,pt and 'Parâmetros de simulação originais, não medições de campo nem aprovação de missão.' or 'Original simulation parameters, not field measurements or mission acceptance.')
end)
