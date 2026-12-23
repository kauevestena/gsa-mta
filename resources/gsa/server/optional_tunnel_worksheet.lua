-- Prepared original optional tunnel board; not a live contract or HIST-06.
local T=GSA.serra_utility_offers
local function tell(player,message)
    outputChatBox('[GSA] '..message,player,190,220,200,false)
end
local function answer(value)
    if value=='yes' or value=='sim' then return true end
    if value=='no' or value=='nao' or value=='não' then return false end
end
addCommandHandler('gsatunneloffer',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local args,pt={...},false
    if args[1]=='en' or args[1]=='pt' then pt=table.remove(args,1)=='pt' end
    local function help()
        tell(player,'/gsatunneloffer [en|pt] [seed [yes|no yes|no]]')
        tell(player,pt and 'Contexto hipotético: primeiro Porto, depois plataforma de nível 4. Exemplo: /gsatunneloffer pt 1 sim sim.'
            or 'Prepared context: first Port unlocked, then level-4 platform available. Example: /gsatunneloffer en 1 yes yes.')
    end
    if #args~=0 and #args~=1 and #args~=3 then return help() end
    local port,platform=true,true
    if #args==3 then
        port,platform=answer(args[2]),answer(args[3])
        if port==nil or platform==nil then return help() end
    end
    local board=T.tunnel_board_reference(args[1] or '0',port,platform)
    if not board then return help() end
    local o=board.offer
    tell(player,o.title[pt and 'pt-BR' or 'en-US']..
        (pt and ': referência do quadro original, sem crédito de campanha, não HIST-06.'
            or ': original board reference, no campaign credit, not HIST-06.'))
    tell(player,string.format(pt and 'Variante %s, área %s; %d feições testemunha. Na cidade, nenhuma feição obrigatória.'
        or 'Variant %s, area %s; %d witness features. No required city feature IDs.',
        o.variant,o.city_area,#o.generator_feature_ids))
    tell(player,string.format(pt and 'Nível %d, LiDAR/IMU/DMI, %d unidades, %d s estimados; valor-base %d Coords / %d XP.'
        or 'Level %d, LiDAR/IMU/DMI, %d units, estimated %d s; base quote %d Coords / %d XP.',
        o.minimum_platform_level,o.storage_units,o.route_estimate_seconds,o.base_coords,o.base_xp))
    tell(player,pt and 'Calmo por padrão. Prazo original: 8 h; expiração: 12 h. Regras históricas do túnel mantidas.'
        or 'Calm by default. Original due: 8 h; expiry: 12 h. Historical tunnel rules unchanged.')
    if not board.listed then
        tell(player,pt and 'Exemplo original: não listado; exige Porto desbloqueado e plataforma de nível 4 disponível.'
            or 'Original example: not listed; requires Port unlocked and level-4 platform available.')
    elseif not board.accept_enabled then
        tell(player,pt and 'Exemplo original: listado, aceite desativado; a galeria da Serra não tem rota jogável na cidade original.'
            or 'Original example: listed, acceptance disabled; the Serra gallery has no playable original city route.')
    else
        tell(player,pt and 'Exemplo original: listado, aceite habilitado para o túnel do Porto. Não inicia contrato neste exemplo.'
            or 'Original example: listed, acceptance enabled for the Port tunnel. This example starts no contract.')
    end
end)
