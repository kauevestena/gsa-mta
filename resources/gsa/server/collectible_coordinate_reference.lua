-- The original fictional coordinate catalogue is not an MTA placement.
-- Deliberately no account, player position, reward or world-object access.
local C=GSA.collectibleCoordinates
local landmarks={
    {'landmark_old_center_zero_stone','Zero Stone of São Datum','Marco Zero de São Datum'},
    {'landmark_old_center_clock_tower','Old Commerce Clock Bench','Referência do Relógio do Comércio'},
    {'landmark_port_customs_pillar','Customs Wharf Pillar','Pilar da Alfândega do Porto'},
    {'landmark_port_lighthouse_bench','Harbor Breakwater Mark','Marco do Quebra-Mar Portuário'},
    {'landmark_waterfront_tide_gauge','Waterfront Tide Gauge Reference','Referência do Marégrafo da Orla'},
    {'landmark_waterfront_promenade_obelisk','Promenade Geodetic Obelisk','Obelisco Geodésico do Calçadão'},
    {'landmark_hills_triangulation_beacon','Serra Triangulation Beacon','Farol de Triangulação da Serra'},
    {'landmark_hills_viaduct_monolith','Viaduct Control Monolith','Monólito de Controle do Viaduto'},
}
local cards={
    {'card_mercator','Mercator'}, {'card_robinson','Robinson'}, {'card_gall_peters','Gall-Peters'},
    {'card_utm','UTM Transverse Mercator','UTM Transversa de Mercator'}, {'card_lambert','Lambert Conformal Conic','Cônica Conforme de Lambert'}, {'card_stereographic','Stereographic','Estereográfica'},
}
local copy={
    en={intro='Original fictional SAO_DATUM_LOCAL_V1: local E/N/U metres from (500000, 7400000, 100). Not GPS, UTM or MTA world positions.',
        active='Original MVP active',unavailable='Unavailable in original MVP',card='Original card; 0 Coords',candidate='candidate',
        day='Original day index %d, five candidate slots (0–4). Day 7 repeats day 0 positions, not IDs.',
        no='Reference only: no world location, accessibility, occupation, collectible or reward is established.'},
    pt={intro='SAO_DATUM_LOCAL_V1 fictício original: E/N/U locais em metros desde (500000, 7400000, 100). Não são GPS, UTM ou posições do MTA.',
        active='Ativo no MVP original',unavailable='Indisponível no MVP original',card='Carta original; 0 Coords',candidate='candidato',
        day='Dia original %d, cinco posições candidatas (0–4). O dia 7 repete posições do dia 0, não IDs.',
        no='Apenas referência: não comprova local, acesso, ocupação, coleta ou recompensa.'}
}
local function tell(player,line) outputChatBox('[GSA Reference] '..line,player) end
local function position(row,lang)
    local p=row.engine_xyz_m -- MTA math adapter: E/N/U offsets, not world placement.
    local value=string.format('E %+.1f / N %+.1f / U %+.1f m',p[1],p[2],p[3])
    return lang=='pt' and value:gsub('%.',',') or value
end
local function usage(player)
    tell(player,'Use /gsacollectiblecoords landmarks|cards [en|pt] or /gsacollectiblecoords eggs [en|pt] <day>.')
end

addCommandHandler('gsacollectiblecoords',function(player,_,kind,lang,day,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    lang=lang or 'en'
    local words=copy[lang]
    if extra or not words or (kind~='landmarks' and kind~='cards' and kind~='eggs') then return usage(player) end
    local eggs={}
    if kind=='eggs' then
        local d=tonumber(day)
        for slot=0,4 do
            local row=C.egg(d,slot)
            if not row then return usage(player) end
            eggs[#eggs+1]=row
        end
    elseif day~=nil then return usage(player) end
    tell(player,words.intro)
    if kind=='landmarks' then
        for _,entry in ipairs(landmarks) do
            local row=C.landmark(entry[1])
            tell(player,string.format('%s: %s. %s.',entry[lang=='pt' and 3 or 2],position(row,lang),
                row.available_in_original_mvp and words.active or words.unavailable))
        end
    elseif kind=='cards' then
        for _,entry in ipairs(cards) do
            local row=C.projectionCard(entry[1])
            tell(player,string.format('%s: %s. %s.',lang=='pt' and (entry[3] or entry[2]) or entry[2],position(row,lang),words.card))
        end
    else
        tell(player,words.day:format(eggs[1].day_index))
        for _,row in ipairs(eggs) do
            tell(player,string.format('%s: %s (%s %d).',row.id,position(row,lang),words.candidate,row.candidate_index))
        end
    end
    tell(player,words.no)
end)
