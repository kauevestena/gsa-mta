-- Original optional PROC-PAVIMENTO prepared rehearsal; never accepts a live job.
local regions={'old_center','port','waterfront','serra'}
local estimates={900,1050,1100,1350}
local storage={160,180,180,210}
local offers={{0,nil,false},{1,nil,false},{2,nil,false},{3,nil,false},{4,'serra',false},{4,'port',true}}
local boards={{6,true,{'old_center','port'}},{5,true,{'old_center','port'}},
              {6,false,{'old_center','port'}},{6,true,{'old_center','serra'}}}
local uploads={{5,.5,true,'van'},{5,-.5,true,'van'},{5.01,0,true,'van'},{5,.51,true,'van'},
               {5,-.51,true,'van'},{5,0,false,'van'},{5,0,true,'pickup'}}
local offices={{0,1,true,true},{1,1,true,true},{0,0,true,true},{0,1,false,true},{0,1,true,false}}
local function evaluate(kind,i)
    if type(i)~='number' or i%1~=0 then return nil end
    if kind=='offer' and offers[i] then
        local s=offers[i];local seed=s[1];local region=s[2] or regions[seed%4+1]
        local j;for index,v in ipairs(regions) do if v==region then j=index end end
        local due=math.max(18000,estimates[j]*5)
        local cityDue=math.max(28800,due)
        return {seed=seed,region_override=s[2],force_calm=s[3],region=region,base_coords=9200+150*(seed%5),
            calm=s[3] or seed%3==0,variant='pavimento_'..region..'_corridor',sector='final_sector_'..region,
            storage_units=storage[j],route_estimate_seconds=estimates[j],generator_due_after=due,
            generator_expires_after=due+7200,city_due_after=cityDue,city_expires_after=cityDue+14400}
    elseif kind=='board' and boards[i] then
        local r=boards[i];local out,unlocked={},{}
        for k,v in ipairs(r[3]) do unlocked[k]=v end
        if r[1]>=6 and r[2] then
            for _,v in ipairs(regions) do for _,u in ipairs(unlocked) do if v==u then out[#out+1]=v end end end
        end
        return {mounted_level=r[1],mounted_owned=r[2],unlocked_regions=unlocked,offered_regions=out}
    elseif kind=='upload' and uploads[i] then
        local r=uploads[i]
        return {distance_to_pad_m=r[1],speed_mps=r[2],correct_sector=r[3],mode=r[4],
            allowed=r[1]<=5 and math.abs(r[2])<=.5 and r[3] and r[4]=='van'}
    elseif kind=='office' and offices[i] then
        local r=offices[i]
        return {pending_returns=r[1],selected_uploaded_slices=r[2],prepared_cloud_pass=r[3],
            prepared_pavement_pass=r[4],approved=r[1]==0 and r[2]>0 and r[3] and r[4]}
    end
end
GSA.pavementHandoff={evaluate=evaluate}
local function tell(player,s) outputChatBox('[GSA Pavement] '..s,player,190,220,200,false) end
local function yn(v,pt) return v and (pt and 'sim' or 'yes') or (pt and 'não' or 'no') end
local function decimal(v,pt)
    local text=string.format('%.2f',v)
    return pt and (text:gsub('%.',',')) or text
end
local function names(items,pt)
    local l={old_center=pt and 'Centro Antigo' or 'Old Center',port=pt and 'Porto' or 'Port',
        waterfront=pt and 'Orla' or 'Waterfront',serra='Serra'}
    local out={};for _,v in ipairs(items) do out[#out+1]=l[v] end
    return #out==0 and (pt and 'nenhuma' or 'none') or table.concat(out,', ')
end
addCommandHandler('gsapavementworksheet',function(p,_,...)
    if not isElement(p) or getElementType(p)~='player' then return end
    local args={...};local pt=false
    if args[1]=='pt' or args[1]=='en' then pt=table.remove(args,1)=='pt' end
    local kind=args[1] or 'offer';local index=args[2] or '1'
    local help='/gsapavementworksheet [en|pt] [offer 1-6|board 1-4|upload 1-7|office 1-5]'
    if #args>2 or type(index)~='string' or not index:match('^[1-7]$') then return tell(p,help) end
    local r=evaluate(kind,tonumber(index));if not r then return tell(p,help) end
    tell(p,pt and 'Perfil municipal de pavimento: só prática opcional, não HIST-11; sem pagamento ou progresso.'
        or 'Municipal pavement profile: optional practice only, not HIST-11; no payment or progression.')
    if kind=='offer' then
        tell(p,string.format(pt and 'Semente %d, região %s, setor %s; modo calmo %s.'
            or 'Seed %d, region %s, sector %s; calm %s.',r.seed,names({r.region},pt),r.sector,yn(r.calm,pt)))
        tell(p,string.format(pt and 'Van nível 6, LiDAR/câmera; %d unidades, %d s de rota; valor-base %d Coords / 240 XP / 3 reputação.'
            or 'Level 6 Van, LiDAR/camera; %d units, %d s route; base quote %d Coords / 240 XP / 3 reputation.',r.storage_units,r.route_estimate_seconds,r.base_coords))
        tell(p,pt and 'Gerador: 5 h / 7 h. Cidade: 8 h / 12 h (prazo / expiração); não 24 h / 30 h.'
            or 'Generator: 5 h / 7 h. City: 8 h / 12 h (due / expiry); not 24 h / 30 h.')
        if r.force_calm then tell(p,pt and 'Modo calmo forçado: exemplo do gerador, não da oferta da cidade.'
            or 'Forced calm: generator example, not a city-board offer.') end
    elseif kind=='board' then
        tell(p,string.format(pt and 'Nível montado %d, plataforma própria %s; regiões liberadas: %s.'
            or 'Mounted level %d, owned %s; unlocked regions: %s.',r.mounted_level,yn(r.mounted_owned,pt),names(r.unlocked_regions,pt)))
        tell(p,(pt and 'Ofertas simuladas da cidade: ' or 'Prepared city offers: ')..names(r.offered_regions,pt))
    elseif kind=='upload' then
        tell(p,pt and 'Envio: somente Van, setor pendente correto, até 5 m e |velocidade| até 0,5 m/s.'
            or 'Upload: Van only, correct pending sector, up to 5 m and |speed| up to 0.5 m/s.')
        tell(p,string.format(pt and '%s m; %s m/s; setor correto %s; veículo %s; permitido %s.'
            or '%s m; %s m/s; correct sector %s; mode %s; allowed %s.',
            decimal(r.distance_to_pad_m,pt),decimal(r.speed_mps,pt),yn(r.correct_sector,pt),r.mode,yn(r.allowed,pt)))
    else
        tell(p,string.format(pt and '%d retornos pendentes, %d fatias enviadas do setor; nuvem aprovada %s; pavimento aprovado %s.'
            or '%d pending returns, %d uploaded sector slices; cloud passes %s; pavement passes %s.',
            r.pending_returns,r.selected_uploaded_slices,yn(r.prepared_cloud_pass,pt),yn(r.prepared_pavement_pass,pt)))
        tell(p,(pt and 'Condições preparadas de revisão atendidas: ' or 'Prepared review conditions pass: ')..yn(r.approved,pt))
        tell(p,pt and 'Nenhuma nuvem ou densidade real é avaliada aqui.' or 'No real cloud or density is evaluated here.')
    end
end)
