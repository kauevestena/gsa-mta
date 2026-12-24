-- Bilingual prepared cell-bias explanation; does not query or alter a live player.
local A=GSA.originalCellMultipathReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacellbias',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacellbias [en|pt]') end
    local a=assert(A.evaluate({seed_hex='000000000000c311',cell_id='célula_01',amplitude_m=2,facade_factor=1},.7312526319111131))
    local b=assert(A.evaluate({seed_hex='000000000000c311',cell_id='célula_01',amplitude_m=2,facade_factor=3},.7312526319111131))
    if lang=='pt' then
        tell(player,('Célula e semente iguais: viés ENU horizontal preparado %.3f, %.3f, %.0f m.'):format(a.multipath_enu_m[1],a.multipath_enu_m[2],a.multipath_enu_m[3]))
        tell(player,('Fator de fachada 3: módulo %.0f → %.0f m sem mudar a direção. Outra célula pode mudar a direção.'):format(a.horizontal_norm_m,b.horizontal_norm_m))
        tell(player,'Correção da base pode cancelar erro comum, não necessariamente o multicaminho local.')
        tell(player,'Amostra preparada de síntese; não executa o RNG original nem altera GNSS ativo, missão ou progresso.')
    else
        tell(player,('Same cell and seed: prepared horizontal ENU bias %.3f, %.3f, %.0f m.'):format(a.multipath_enu_m[1],a.multipath_enu_m[2],a.multipath_enu_m[3]))
        tell(player,('Facade factor 3: magnitude %.0f → %.0f m without a direction change. Another cell may change direction.'):format(a.horizontal_norm_m,b.horizontal_norm_m))
        tell(player,'A base correction can cancel common error, not necessarily local multipath.')
        tell(player,'Prepared synthesis sample; no original RNG replay, live GNSS, mission or progress change.')
    end
end)
