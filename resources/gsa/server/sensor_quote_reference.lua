-- Original basic sensor quote preview; not a purchase or an installation.
local Q,J=GSA.originalSensorQuotes,GSA.codec
local owned_levels={handcart=0,bicycle=1,scooter=2,car=3}
local platforms={
    en={'Handcart','Bicycle','Scooter','Survey car','Kombi','Pickup','Van'},
    pt={'Carrinho','Bicicleta','Scooter','Carro de levantamento','Kombi','Picape','Van'}
}
local copy={
    en={source='Original basic sensor quote; selected level %d (%s), global reputation %d.',
        career='From verified implemented career records; requested platform is owned or the starting handcart. This is not the active vehicle.',
        prepared='Prepared platform and global reputation; no account read.',
        nav='Navigation GNSS',lidar='Basic LiDAR',eligible='Original platform gate passes',
        blocked='Blocked: original LiDAR requires level 4',invalid='Could not verify an eligible owned platform or campaign record.',
        note='Reference only: price before debit. No purchase, installed sensor, grade, QC or campaign effect.'},
    pt={source='Cotação básica original; nível %d (%s), reputação global %d.',
        career='Registros confirmados da carreira implementada; plataforma solicitada é própria ou o carrinho inicial. Não indica veículo ativo.',
        prepared='Plataforma e reputação global simuladas; sem leitura de conta.',
        nav='GNSS de navegação',lidar='LiDAR básico',eligible='Nível original permite',
        blocked='Bloqueado: LiDAR original exige nível 4',invalid='Não foi possível verificar plataforma própria ou registro de campanha.',
        note='Apenas referência: preço antes do débito. Sem compra, sensor instalado, nível técnico, CQ ou efeito na campanha.'}
}
local function tell(p,s) outputChatBox('[GSA Sensor Reference] '..s,p) end
local function quote(id,price,level,rep)
    return Q.reference({kind='basic',sensor_upgrade_id=id,target_grade=J.null,base_price_coords=price,
        platform_level=level,global_reputation=rep,client_reputation=0,client_id=J.null,
        requires_lidar_slot=id=='lidar_basic',minimum_platform_level=0})
end
local function career(player,platform)
    local level=owned_levels[platform]
    if level==nil then return nil end
    local account=getPlayerAccount(player)
    if not account or isGuestAccount(account) then return nil end
    if level>0 then
        local offer,owner=GSA.story_shop.inspect(player,platform)
        if not offer or not offer.owned or owner~=account then return nil end
    end
    local reputation=0
    for i=1,4 do
        local campaign,owner,why=GSA.story.load(player,string.format('HIST-%02d',i))
        if getPlayerAccount(player)~=account or (campaign and owner~=account) then return nil end
        if campaign then reputation=reputation+GSA.progression.view(campaign).story_reputation
        elseif why~='mission_locked' then return nil end
    end
    return level,reputation
end
local function usage(p)
    tell(p,'Use /gsasensorquote career en handcart|bicycle|scooter|car or /gsasensorquote example pt <level 0-6> <global reputation>.')
end
addCommandHandler('gsasensorquote',function(p,_,mode,lang,arg1,arg2,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    local words=copy[lang or 'en'];lang=lang or 'en'
    if not words or extra or (mode~='career' and mode~='example') then return usage(p) end
    local level,rep
    if mode=='career' then
        if arg2 or owned_levels[arg1]==nil then return usage(p) end
        level,rep=career(p,arg1)
        if level==nil then return tell(p,words.invalid) end
    else level,rep=tonumber(arg1),tonumber(arg2) end
    local nav,lidar=quote('navigation_gnss',180,level,rep),quote('lidar_basic',5000,level,rep)
    if not nav or not lidar then return usage(p) end
    tell(p,mode=='career' and words.career or words.prepared)
    tell(p,words.source:format(level,platforms[lang][level+1],rep))
    for _,row in ipairs({{nav,words.nav},{lidar,words.lidar}}) do
        local q,name=row[1],row[2]
        local discount=string.format('%.1f%%',100*q.discount_fraction)
        if lang=='pt' then discount=discount:gsub('%.',',') end
        tell(p,string.format('%s: %d → %d Coords (%s). %s.',name,q.base_price_coords,q.final_price_coords,
            discount,q.eligible and words.eligible or words.blocked))
    end
    tell(p,words.note)
end)
