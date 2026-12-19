-- Original F18 card text; checked against the pinned shared catalog by CI.
local cards = {
    ['mercator'] = {
        en = {"Projection Card: Mercator", "Marine and urban conformal navigation keeping local angles true.", "Area inflation increases rapidly toward high latitudes."},
        pt = {"Carta de Projeção: Mercator", "Navegação marítima e urbana conforme preservando ângulos locais.", "Infla fortemente áreas em altas latitudes."},
    },
    ['robinson'] = {
        en = {"Projection Card: Robinson", "Balanced world thematic atlases trading small shape and area errors.", "Neither strictly conformal nor equal-area."},
        pt = {"Carta de Projeção: Robinson", "Atlas mundiais equilibrados conciliando forma e área.", "Não é estritamente conforme nem equivalente em área."},
    },
    ['gall-peters'] = {
        en = {"Projection Card: Gall-Peters", "Equal-area thematic comparisons across continents and latitudes.", "Stretches shapes north-south near the equator and squashes near poles."},
        pt = {"Carta de Projeção: Gall-Peters", "Comparações temáticas equivalentes em área entre continentes e latitudes.", "Alonga formas norte-sul no equador e achata próximo aos polos."},
    },
    ['utm'] = {
        en = {"Projection Card: UTM Transverse Mercator", "High-precision regional engineering and surveying within 6-degree zones.", "Scale factor grows away from central meridian; avoid spanning multiple zones."},
        pt = {"Carta de Projeção: UTM Transversa de Mercator", "Engenharia regional e levantamentos em fusos de 6 graus.", "Fator de escala cresce ao afastar do meridiano central; evitar cruzar fusos."},
    },
    ['lambert'] = {
        en = {"Projection Card: Lambert Conformal Conic", "East-west mid-latitude corridors and aeronautical charts.", "Scale distortion increases north and south of standard parallels."},
        pt = {"Carta de Projeção: Cônica Conforme de Lambert", "Corredores leste-oeste de médias latitudes e cartas aeronáuticas.", "Distorção de escala cresce ao norte e sul dos paralelos padrão."},
    },
    ['stereographic'] = {
        en = {"Projection Card: Stereographic", "Polar mapping and true-circle local conformal horizon plots.", "Scale grows radially outward from the point of tangency."},
        pt = {"Carta de Projeção: Estereográfica", "Cartografia polar e plotagem conforme de círculos no horizonte.", "Escala cresce radialmente a partir do ponto de tangência."},
    },
}

local prefix = '[GSA Reference] '
local hints = 'mercator, robinson, gall-peters, utm, lambert, stereographic'
local locales = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}

addCommandHandler('gsaprojection', function(player, _, name, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local key = name and name:lower()
    local language = locale and locales[locale:lower()] or nil
    if extra or not key or not cards[key] or (locale and not language) then
        outputChatBox(prefix .. '/gsaprojection <card> [en|pt]: ' .. hints, player)
        return
    end
    for _, line in ipairs(cards[key][language or 'en']) do
        outputChatBox(prefix .. line, player)
    end
end)
