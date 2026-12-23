-- Original optional PROC-PLACAS selected-ID adjacency. Coordinates in these
-- examples are fictional, not map placement, HIST-04 or a live inventory.
local ids={'sign_02','sign_04','sign_05'}
local ref={sign_02={0,0,0},sign_04={5,0,0},sign_05={10,0,0}}
local cases={
    {id='common_shift', measured={sign_02={7,-3,1},sign_04={12,-3,1},sign_05={17,-3,1}}},
    {id='height_only', measured={sign_02={0,0,0},sign_04={5,0,0},sign_05={10,0,2}}},
    {id='missing_middle', measured={sign_02={0,0,0},sign_05={10,0,0}}},
    {id='missing_end', measured={sign_02={0,0,0},sign_04={5,0,0}}},
    {id='below_limit', measured={sign_02={0,0,0},sign_04={5.149,0,0},sign_05={10.298,0,0}}},
    {id='above_limit', measured={sign_02={0,0,0},sign_04={5.151,0,0},sign_05={10.302,0,0}}},
}
local function length(a,b,horizontal)
    return math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2+(horizontal and 0 or (b[3]-a[3])^2))
end
local function evaluate(index)
    local case=cases[index]
    if not case then return nil end
    local measured=case.measured
    local pairs,sq3,sq2={},0,0
    for i=1,#ids-1 do
        local a,b=ids[i],ids[i+1]
        -- Never bridge a missing intermediate selected sign.
        if measured[a] and measured[b] then
            local d3,d2=length(measured[a],measured[b]),length(measured[a],measured[b],true)
            pairs[#pairs+1]={first=a,second=b,distance_3d_m=d3,horizontal_m=d2}
            sq3=sq3+(d3-length(ref[a],ref[b]))^2
            sq2=sq2+(d2-length(ref[a],ref[b],true))^2
        end
    end
    local n=#pairs
    local original,observed={},{}
    for _,id in ipairs(ids) do
        original[id]={ref[id][1],ref[id][2],ref[id][3]}
        if measured[id] then observed[id]={measured[id][1],measured[id][2],measured[id][3]} end
    end
    local r=n>0 and math.sqrt(sq3/n) or nil
    local h=n>0 and math.sqrt(sq2/n) or nil
    local pass=r~=nil and r<=.15+1e-12
    local all=true
    for _,id in ipairs(ids) do if not measured[id] then all=false end end
    return {reference_enu_m=original,measured_enu_m=observed,pairs=pairs,evaluated_pairs=n,relative_rmse_m=r,horizontal_diagnostic_rmse_m=h,
        relative_status=r==nil and 'insufficient_data' or (pass and 'passed' or 'failed'),
        all_assigned_present=all,review_pass_if_other_gates_pass=all and pass}
end
GSA.signPairPractice={evaluate=evaluate}
local copy={
    en={title='Optional signage, seed 0: fictional positions. Practice only; not HIST-04 or a delivery.',
        names={'Common translation','Height-only discrepancy','Missing middle sign','Missing end sign','Below limit','Above limit'},
        position='Sign %s: ENU reference (%s); observed (%s).',
        pair='Signs %s–%s: 3D %s m / horizontal %s m (reference 5 m).',
        score='3D RMSE %s (%s); horizontal diagnostic %s; %d adjacent pair(s).',
        complete='All three assigned signs present.',missing='Incomplete inventory; missing at least one assigned sign.',
        passing='Practice conditions pass if other gates pass.',fail='Practice conditions fail.',
        status={passed='pass',failed='fail',insufficient_data='insufficient data'}, absent='unavailable'},
    pt={title='Sinalização opcional, semente 0: posições fictícias. Só prática; não é HIST-04 nem entrega.',
        names={'Translação comum','Erro somente em altura','Placa intermediária ausente','Última placa ausente','Abaixo do limite','Acima do limite'},
        position='Placa %s: ENU de referência (%s); medida (%s).',
        pair='Placas %s–%s: 3D %s m / horizontal %s m (referência de 5 m).',
        score='RMSE 3D %s (%s); diagnóstico horizontal %s; %d par(es) adjacentes.',
        complete='As três placas designadas estão presentes.',missing='Inventário incompleto; falta pelo menos uma placa.',
        passing='Condições da prática atendidas se os demais critérios passarem.',fail='Condições da prática não atendidas.',
        status={passed='passa',failed='não passa',insufficient_data='dados insuficientes'},absent='ausente'}
}
local function tell(p,line) outputChatBox('[GSA Sign Pairs] '..line,p,190,220,200,false) end
addCommandHandler('gsasignpairs',function(p,_,lang,choice,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    if not choice and type(lang)=='string' and lang:match('^[1-6]$') then choice=lang;lang='en' end
    local text=copy[lang or 'en']
    if extra or not text or type(choice)~='string' or not choice:match('^[1-6]$') then
        return tell(p,'Use /gsasignpairs [en|pt] <1-6>.')
    end
    local i=tonumber(choice)
    local r=evaluate(i)
    local function number(n)
        if n==nil then return text.absent end
        local s=string.format('%.3f',n)
        return lang=='pt' and (s:gsub('%.',',')) or s
    end
    tell(p,text.title)
    tell(p,text.names[i])
    local function coordinates(position)
        if not position then return text.absent end
        return table.concat({number(position[1]),number(position[2]),number(position[3])},lang=='pt' and '; ' or ', ')
    end
    for _,id in ipairs(ids) do
        tell(p,text.position:format(id:sub(-2),coordinates(r.reference_enu_m[id]),coordinates(r.measured_enu_m[id])))
    end
    for _,pair in ipairs(r.pairs) do
        tell(p,text.pair:format(pair.first:sub(-2),pair.second:sub(-2),number(pair.distance_3d_m),number(pair.horizontal_m)))
    end
    local rmse=number(r.relative_rmse_m)..(r.relative_rmse_m~=nil and ' m' or '')
    local h=number(r.horizontal_diagnostic_rmse_m)..(r.horizontal_diagnostic_rmse_m~=nil and ' m' or '')
    tell(p,text.score:format(rmse,text.status[r.relative_status],h,r.evaluated_pairs))
    tell(p,r.all_assigned_present and text.complete or text.missing)
    tell(p,r.review_pass_if_other_gates_pass and text.passing or text.fail)
end)
