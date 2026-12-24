-- Read-only prepared examples of the original angular observation.
local H=GSA.originalHeadingReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsaheading',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsaheading [en|pt]') end
    local a=assert(H.observe_prepared({level=0,prepared_true_heading_deg=179,reliable=true,prepared_standard_normal_draw=1}))
    local seq=assert(H.availability_sequence(0,{true,false,false,true,false,true}))
    if lang=='pt' then
        tell(player,('Rumo original: sigma dos níveis 0, 1, 2 = 3°, 2°, 1°. Ângulo preparado 179° + 3° resulta em %.0f° no intervalo [-180°,180°).'):format(a.measured_deg))
        tell(player,'Sem observação confiável, rumo e sigma estão ausentes; posição disponível não implica rumo disponível.')
        tell(player,('Seis tentativas (IDs 0–5), %d observações com ruído independente; tentativas indisponíveis não consomem amostra.'):format(seq.independent_draws))
        tell(player,'Exemplos preparados; não estima rumo real, não muda o filtro, missão ou progresso.')
    else
        tell(player,('Original heading: levels 0, 1, 2 use sigma 3°, 2°, 1°. Prepared 179° + 3° wraps to %.0f° in [-180°,180°).'):format(a.measured_deg))
        tell(player,'Without a reliable observation, heading and sigma are missing; position availability does not imply heading availability.')
        tell(player,('Six attempts (IDs 0–5), %d independent noise draws; unavailable attempts consume no draw.'):format(seq.independent_draws))
        tell(player,'Prepared examples; no live heading estimate, filter, mission or progress changes.')
    end
end)
