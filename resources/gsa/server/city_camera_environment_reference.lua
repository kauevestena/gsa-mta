-- Prepared private Geopédia example only; never changes live weather or photos.
local A=GSA.originalCityCameraEnvironmentReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacitylens',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacitylens [en|pt]') end
    local function pct(speed,paint)
        return assert(A.evaluate({is_night=false,is_raining=true,rain_intensity=1,
            speed_mps=speed,persistent_obstruction_fraction=paint})).effective_obstruction_fraction*100
    end
    if lang=='pt' then
        tell(player,('Chuva máxima: parado %.0f%%; a 2 m/s %.0f%%; a 7 m/s %.0f%%.'):format(pct(0,0),pct(2,0),pct(7,0)))
        tell(player,('Com 45%% de tinta, a 2 m/s: %.0f%%. A obstrução por chuva é instantânea, não acumulada.'):format(pct(2,.45)))
        tell(player,'Acima de 20% reprova o critério de obstrução; exatamente 20% não garante aprovação geral da imagem.')
        tell(player,'Exemplo preparado do original; não altera clima, lente, fotos, missão ou progresso.')
    else
        tell(player,('Full rain: stopped %.0f%%; at 2 m/s %.0f%%; at 7 m/s %.0f%%.'):format(pct(0,0),pct(2,0),pct(7,0)))
        tell(player,('With 45%% paint, at 2 m/s: %.0f%%. Rain obstruction is instantaneous, not accumulated.'):format(pct(2,.45)))
        tell(player,'Above 20% fails the obstruction criterion; exactly 20% does not guarantee overall image acceptance.')
        tell(player,'Prepared original example; no weather, lens, photo, mission or progress change.')
    end
end)
