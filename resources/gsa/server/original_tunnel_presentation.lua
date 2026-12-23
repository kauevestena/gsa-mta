-- Original tunnel presentation, prepared reported inputs only; no live review.
local cues={["city.lidar.field_brief"]={["en"]="Drive to the west Port tunnel pad with the Kombi. Turn LiDAR on and hold still on both orange pads for a zero-velocity update. Scan the 200 m marked lane at about 3 m/s. Upload at the portals or the blue middle pad and deliver at the Office.",["pt"]="Leve a Kombi à plataforma oeste do túnel do Porto. Ligue o LiDAR e pare sobre as duas plataformas laranja para obter a atualização de velocidade zero. Varra os 200 m da faixa demarcada a cerca de 3 m/s. Descarregue nos portais ou na plataforma azul central e entregue no Escritório."},["city.lidar.capture_status"]={["en"]="Returns aboard {0} · Protected {1} · Skipped ticks (no pose {2}, no storage or power {3})",["pt"]="Retornos a bordo {0} · Protegidos {1} · Passos ignorados (sem pose {2}, sem espaço ou energia {3})"},["city.tunnel.portal_rework"]={["en"]="Collect and upload a stationary observation at each orange portal pad, then process again.",["pt"]="Colete e descarregue uma observação parada em cada plataforma laranja. Em seguida, processe novamente."},["city.tunnel.road_rework"]={["en"]="Survey the missing road sections and check panels in the office report, then upload and process again.",["pt"]="Recolete os trechos e as placas de checagem indicados no relatório. Descarregue e processe novamente."},["city.tunnel.report"]={["en"]="Portal stops {0}/2 · Cells at target density {1}/{2} ({3:P1}, target 90%)\nRoad density {4:F1} pts/m² · Worst check panel RMSE {5} m (≤0.20 m) · Relative height RMSE {6} m (≤0.10 m)",["pt"]="Paradas nos portais {0}/2 · Células na densidade exigida {1}/{2} ({3:P1}, meta 90%)\nDensidade da pista {4:F1} pts/m² · Pior RMSE das placas {5} m (≤0,20 m) · RMSE altimétrico relativo {6} m (≤0,10 m)"},["city.tunnel.gaps"]={["en"]="Road sections to revisit, measured from the west mouth: {0}",["pt"]="Trechos para recoletar, medidos a partir da boca oeste: {0}"},["city.tunnel.portal_observed"]={["en"]="Zero-velocity portal observation recorded. Upload it with your scan.",["pt"]="Observação de velocidade zero registrada no portal. Descarregue com a varredura."}}
local cases={
    {["id"]="pending-portal-not-protected",["field"]={["aboard"]=800,["protected"]=0,["skipped_no_pose"]=5,["skipped_no_capacity"]=2}},
    {["id"]="one-protected-portal",["field"]={["aboard"]=80,["protected"]=2400,["skipped_no_pose"]=7,["skipped_no_capacity"]=3},["review"]={["portals"]=1,["covered"]=42,["total"]=50,["fraction"]=0.84,["density"]=5.2,["failed"]=true,["missing_offsets_m"]={0,2,18,20,22,38,180,182}}},
    {["id"]="two-portals-missing-plate",["field"]={["aboard"]=0,["protected"]=4800,["skipped_no_pose"]=1,["skipped_no_capacity"]=0},["review"]={["portals"]=2,["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.3,["worst"]=0.113,["failed"]=true,["missing_offsets_m"]={}}},
    {["id"]="two-portals-density-gap",["field"]={["aboard"]=200,["protected"]=3600,["skipped_no_pose"]=2,["skipped_no_capacity"]=1},["review"]={["portals"]=2,["covered"]=44,["total"]=50,["fraction"]=0.88,["density"]=5,["worst"]=0.15,["relative"]=0.081,["failed"]=true,["missing_offsets_m"]={40,42,58,60,62,198}}},
    {["id"]="two-portals-vertical-rework",["field"]={["aboard"]=0,["protected"]=5100,["skipped_no_pose"]=0,["skipped_no_capacity"]=0},["review"]={["portals"]=2,["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.4,["worst"]=0.201,["relative"]=0.1,["failed"]=true,["missing_offsets_m"]={}}},
    {["id"]="passing-report-not-settlement",["field"]={["aboard"]=0,["protected"]=5200,["skipped_no_pose"]=0,["skipped_no_capacity"]=0},["review"]={["portals"]=2,["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.6,["worst"]=0.16,["relative"]=0.079,["failed"]=false,["missing_offsets_m"]={}}}
}
local function cue(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    return cues[id] and cues[id][lang]
end
local function number(value,precision,lang)
    local s=string.format("%."..precision.."f",value)
    return lang=="pt" and (s:gsub("%.",",")) or s
end
local function metres(value,lang)
    if value==nil or value~=value or math.abs(value)==math.huge then return "—" end
    return number(value,3,lang)
end
local function render(template,args,lang)
    return (template:gsub("{(%d+)([^}]*)}",function(i,fmt)
        local n=tonumber(i);local v=args[n+1]
        local p=fmt:match("^:P(%d+)$")
        if p then return number(100*v,p,lang).."%" end
        p=fmt:match("^:F(%d+)$")
        if p then return number(v,p,lang) end
        return tostring(v)
    end))
end
local function ids() local a={};for _,c in ipairs(cases) do a[#a+1]=c.id end;return a end
local function read(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    for _,c in ipairs(cases) do
        if c.id==id then
            local f,r=c.field,c.review
            local out={id=id,field_args={f.aboard,f.protected,f.skipped_no_pose,f.skipped_no_capacity},revisit_ranges={}}
            out.field_text=render(cue(lang,"city.lidar.capture_status"),out.field_args,lang)
            if r then
                out.report_args={r.portals,r.covered,r.total,r.fraction,r.density,r.worst,r.relative}
                out.report_text=render(cue(lang,"city.tunnel.report"),{r.portals,r.covered,r.total,r.fraction,r.density,metres(r.worst,lang),metres(r.relative,lang)},lang)
                if r.failed then
                    out.feedback=r.portals<2 and "city.tunnel.portal_rework" or "city.tunnel.road_rework"
                    out.feedback_text=cue(lang,out.feedback)
                    local seen,labels={},{}
                    for _,offset in ipairs(r.missing_offsets_m) do
                        local start=math.floor(offset/20)*20
                        if not seen[start] then
                            seen[start]=true;out.revisit_ranges[#out.revisit_ranges+1]={start,start+20}
                            labels[#labels+1]=start.."–"..(start+20).." m"
                        end
                    end
                    if #labels>0 then out.revisit_text=render(cue(lang,"city.tunnel.gaps"),{table.concat(labels,", ")},lang) end
                end
            end
            return out
        end
    end
    return nil
end
GSA.originalTunnelPresentation={ids=ids,read=read,cue=cue}
local function tell(p,s)
    for line in s:gmatch("[^\n]+") do outputChatBox("[GSA Tunnel Display] "..line,p,190,220,200,false) end
end
addCommandHandler("gsatunneldisplay",function(player,_,lang,id,extra)
    if not isElement(player) or getElementType(player)~="player" then return end
    lang=lang or "en";id=id or "list"
    if extra or (lang~="en" and lang~="pt") then return tell(player,"/gsatunneldisplay [en|pt] [list|briefing|case-id]") end
    local pt=lang=="pt"
    if id=="list" then
        tell(player,pt and "Exemplos preparados, não dados atuais:" or "Prepared examples, not current data:")
        for _,name in ipairs(ids()) do tell(player,name) end
        return
    end
    if id=="briefing" then
        tell(player,pt and "Instruções e aviso originais; nenhuma observação é registrada." or "Original instructions and notice; no observation is recorded.")
        tell(player,cue(lang,"city.lidar.field_brief"));tell(player,cue(lang,"city.tunnel.portal_observed"))
        return
    end
    local row=read(lang,id)
    if not row then return tell(player,"/gsatunneldisplay [en|pt] [list|briefing|case-id]") end
    tell(player,pt and "Exemplo preparado: apresentação, não aprovação ou pagamento." or "Prepared example: display, not approval or payment.")
    tell(player,row.field_text)
    if not row.report_text then return tell(player,pt and "Sem revisão de escritório neste exemplo." or "No Office review in this example.") end
    tell(player,row.report_text)
    if row.revisit_text then tell(player,row.revisit_text) end
    if row.feedback_text then tell(player,row.feedback_text) end
end)
