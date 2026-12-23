-- The optional original Serra earthworks reference. Not a live contract.
local E=GSA.serra_utility_offers
local function tell(player,message)
    outputChatBox('[GSA] '..message,player,190,220,200,false)
end
local function yes(value,pt)
    if pt then return value and 'sim' or 'não' end
    return value and 'yes' or 'no'
end
addCommandHandler('gsaearthworksworksheet',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local args,pt={...},false
    if args[1]=='pt' or args[1]=='en' then pt=table.remove(args,1)=='pt' end
    local mode=args[1] or 'offer'
    local function help()
        tell(player,'/gsaearthworksworksheet [en|pt] [offer seed|upload|office]')
    end
    if mode=='offer' and #args<=2 then
        local offer=E.generate_earthworks(args[2] or '0')
        if not offer then return help() end
        tell(player,offer.title[pt and 'pt-BR' or 'en-US']..
            (pt and ': exercício opcional, não HIST-10 ou HIST-11; sem crédito.' or ': optional practice, not HIST-10 or HIST-11; no credit.'))
        tell(player,string.format(pt and 'Variante: %s; rota gerada: %s; %d feições testemunha.'
            or 'Variant: %s; generator route: %s; %d witness features.',
            offer.variant,offer.generator_area,#offer.generator_feature_ids))
        tell(player,string.format(pt and 'Ambas as variantes usam %s na cidade, sem lista de feições obrigatórias.'
            or 'Both variants use %s in the playable city, with no required feature list.',offer.city_area))
        tell(player,string.format(pt and 'Nível %d, LiDAR/IMU/DMI, %d unidades, estimativa de %d s; valor-base %d Coords / %d XP.'
            or 'Level %d, LiDAR/IMU/DMI, %d units, estimated %d s; base quote %d Coords / %d XP.',
            offer.minimum_platform_level,offer.storage_units,offer.route_estimate_seconds,offer.base_coords,offer.base_xp))
    elseif mode=='upload' and #args==1 then
        tell(player,pt and 'Envio original: setor pendente correto, até 5 m, velocidade absoluta até 0,5 m/s, pickup ou van. Só exemplos.'
            or 'Original upload: correct pending sector, up to 5 m, absolute speed up to 0.5 m/s, pickup or van. Examples only.')
        for _,e in ipairs(E.earthworks_upload_examples()) do
            local pass=E.earthworks_upload(e.distance,e.speed,e.sector,e.level)
            tell(player,string.format(pt and '%s: %.2f m, %.2f m/s, setor correto %s, nível %d; permitido %s.'
                or '%s: %.2f m, %.2f m/s, correct sector %s, level %d; allowed %s.',
                e.id,e.distance,e.speed,yes(e.sector,pt),e.level,yes(pass,pt)))
        end
    elseif mode=='office' and #args==1 then
        tell(player,pt and 'Revisão original: sem retornos pendentes; fatias calibradas do setor e pontos aceitos; relatório de nuvem já avaliado.'
            or 'Original review: no pending returns; calibrated sector slices and accepted points; already evaluated cloud report.')
        for _,e in ipairs(E.earthworks_office_examples()) do
            local pass=E.earthworks_office(e.pending,e.slices,e.points,e.cloud)
            tell(player,string.format(pt and '%s: %d pendentes, %d fatias, %d pontos, nuvem aprovada %s; entrega %s.'
                or '%s: %d pending, %d slices, %d points, cloud passes %s; delivery %s.',
                e.id,e.pending,e.slices,e.points,yes(e.cloud,pt),yes(pass,pt)))
        end
        tell(player,pt and 'O exemplo não mede densidade nem aprova uma nuvem real.'
            or 'This exercise does not measure density or approve a real cloud.')
    else help() end
end)
