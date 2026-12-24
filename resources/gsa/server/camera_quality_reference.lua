-- Private prepared lesson; no capture, mission or progression operations.
local A=GSA.originalCameraQualityReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacameraquality',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacameraquality [en|pt]') end
    local c={is_night=false,sun_angle_deg=10,base_clipping_fraction=.2,lens_obstruction_fraction=.2,prepared_max_blur_px=3,visible_feature_count=1}
    local limit=assert(A.evaluate(c))
    c.is_night=true;c.sun_angle_deg=5;c.base_clipping_fraction=.02;c.lens_obstruction_fraction=.05;c.prepared_max_blur_px=4
    local glare=assert(A.evaluate(c))
    assert(limit.passed and not glare.passed and glare.clipping_exceeded and glare.blur_exceeded)
    if lang=='pt' then
        tell(player,'Câmera inicial original: 1/500 s de dia, 1/60 s à noite; ruído reportado de 0,5 e 1,5 px.')
        tell(player,'3 px de arrasto e 20% de saturação/obstrução: os limites são inclusivos, mas precisa de feição visível.')
        tell(player,('Exemplo: sol a 5 graus, base de 2%%, saturação %.1f%%, arrasto de 4 px. Falha nos dois limites.'):format(glare.clipping_fraction*100):gsub('%.', ',' ,1))
        tell(player,'Exemplo preparado; não avalia fotos reais nem altera lente, clima, missão ou progresso.')
    else
        tell(player,'Original initial camera: 1/500 s by day, 1/60 s at night; reported noise 0.5 and 1.5 px.')
        tell(player,'3 px blur and 20% clipping/obstruction: inclusive maxima, but at least one visible feature is needed.')
        tell(player,('Example: sun angle 5 degrees, 2%% base, %.1f%% clipping, 4 px blur. Both limits fail.'):format(glare.clipping_fraction*100))
        tell(player,'Prepared example; no real photo evaluation, lens, weather, mission or progress change.')
    end
end)
