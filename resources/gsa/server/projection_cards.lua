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

-- Original Geopédia wording is separate from the curated collectible card.
local articles = {
    ['mercator'] = {
        en = {
            "Map Card: Mercator Conformal",
            "Preserves bearing lines on navigation plots while blowing up polar areas.",
            "Local angle preservation (conformal); scale sec(phi) grows rapidly with latitude.",
            "Conceptual cartographic card; city physics runs on local metric ENU.",
        },
        pt = {
            "Carta de Projeção: Mercator Conforme",
            "Mantém rumos verdadeiros em rotas náuticas, ampliando áreas próximas aos polos.",
            "Preservação angular local (conforme); fator de escala cresce com sec(phi).",
            "Carta conceitual pedagógica; a física urbana roda em ENU métrico local.",
        },
    },
    ['robinson'] = {
        en = {
            "Map Card: Robinson Compromise",
            "Used in textbook wall maps for pleasing global proportions.",
            "Balanced shape and area tradeoffs across populated latitudes.",
            "Not intended for local survey distance measurements.",
        },
        pt = {
            "Carta de Projeção: Compromisso de Robinson",
            "Popular em mapas-múndi didáticos por equilibrar proporções globais.",
            "Compromisso visual entre deformação angular e de área em médias latitudes.",
            "Inadequada para medições topográficas métricas de rua.",
        },
    },
    ['gall-peters'] = {
        en = {
            "Map Card: Gall-Peters Equal-Area",
            "Compare fair surface sizes across regions without area bias.",
            "Exact area preservation across every polygon on Earth.",
            "Severe angular shear makes it unsuitable for street navigation.",
        },
        pt = {
            "Carta de Projeção: Gall-Peters Equivalente",
            "Permite comparar áreas reais entre regiões sem viés polar.",
            "Preservação exata de áreas para qualquer polígono terrestre.",
            "Forte distorção angular impede uso direto em navegação.",
        },
    },
    ['utm'] = {
        en = {
            "Map Card: UTM Engineering Zones",
            "Standard 6-degree municipal survey strips minimize scale distortion.",
            "Central scale factor 0.9996 keeping distortion within parts per thousand.",
            "São Datum uses a purely local engineering origin instead of an official EPSG UTM zone.",
        },
        pt = {
            "Carta de Projeção: Fusos UTM de Engenharia",
            "Faixas de 6 graus reduzem deformações lineares em cadastros municipais.",
            "Fator de escala k0 = 0,9996 mantendo erro linear sob partes por mil.",
            "São Datum utiliza origem local própria em vez de zona UTM oficial.",
        },
    },
    ['lambert'] = {
        en = {
            "Map Card: Lambert Conformal Conic",
            "Fits east-west transit corridors and continental aviation sheets cleanly.",
            "True scale along two chosen standard parallels.",
            "Conceptual cartographic reference card.",
        },
        pt = {
            "Carta de Projeção: Cônica Conforme de Lambert",
            "Ajusta corredores leste-oeste e cartas aeronáuticas de médias latitudes.",
            "Escala verdadeira ao longo de dois paralelos padrão escolhidos.",
            "Carta conceitual didática do álbum cartográfico.",
        },
    },
    ['stereographic'] = {
        en = {
            "Map Card: Conformal Stereographic",
            "Projects hemispherical sky-visibility domes used in your GNSS obstruction plot.",
            "Maps sky azimuth and elevation cleanly to a circular polar diagram.",
            "Edge radial scale stretches near the horizon.",
        },
        pt = {
            "Carta de Projeção: Estereográfica Conforme",
            "Projeta domos celestes hemisféricos usados no radar de visibilidade GNSS.",
            "Mapeia azimute e elevação do céu em disco polar sem quebrar ângulos.",
            "Escala radial alonga próximo à borda do horizonte.",
        },
    },
}

local prefix = '[GSA Reference] '
local hints = 'mercator, robinson, gall-peters, utm, lambert, stereographic'
local locales = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}

addCommandHandler('gsaprojection', function(player, _, name, locale, view, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local key = name and name:lower()
    local language = locale and locales[locale:lower()] or nil
    if extra or (view and view ~= 'article') or not key or not cards[key] or (locale and not language) then
        outputChatBox(prefix .. '/gsaprojection <card> [en|pt] [article]: ' .. hints, player)
        return
    end
    language = language or 'en'
    local display = cards[key][language]
    if view == 'article' then
        outputChatBox(prefix .. (language == 'pt'
            and 'Verbete original (somente leitura; não concede carta).'
            or 'Original article (read-only; does not award a card).'), player)
        display = articles[key][language]
    end
    for _, line in ipairs(display) do
        outputChatBox(prefix .. line, player)
    end
end)
