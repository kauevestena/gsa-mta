-- Original viaduct Office worksheet: prepared reports only, no live state.
local cues={["city.viaduct.height_instructions"]={["en"]="Vertical controls in metres. The field sheet supplies ellipsoidal height h and geoid separation N. Report both h and orthometric height H using H = h − N.",["pt"]="Controles verticais em metros. A ficha fornece a altura elipsoidal h e a ondulação geoidal N. Informe h e a altura ortométrica H usando H = h − N."},["city.viaduct.control"]={["en"]="{0} · h {1:F3} m · N {2:F3} m",["pt"]="{0} · h {1:F3} m · N {2:F3} m"},["city.viaduct.h"]={["en"]="Ellipsoidal h",["pt"]="h elipsoidal"},["city.viaduct.big_h"]={["en"]="Orthometric H",["pt"]="H ortométrica"},["city.viaduct.incomplete_heights"]={["en"]="Enter both heights for all three controls.",["pt"]="Informe as duas alturas para os três controles."},["city.viaduct.cloud_rework"]={["en"]="Revisit the missing underside sections or check panels, then upload and process again.",["pt"]="Recolete os trechos ausentes da face inferior ou os painéis de checagem, envie e processe novamente."},["city.viaduct.report"]={["en"]="Deck cells at target density {0}/{1} ({2:P1}, target 90%) · Mean density {3:F1} pts/m²\nWorst check panel RMSE {4} m (≤0.20 m) · Relative height RMSE {5} m (≤0.10 m)\nVertical reference · {6}",["pt"]="Células do tabuleiro na densidade-alvo {0}/{1} ({2:P1}, meta 90%) · Densidade média {3:F1} pts/m²\nMaior RMSE dos painéis {4} m (≤0,20 m) · RMSE altimétrico relativo {5} m (≤0,10 m)\nReferência vertical · {6}"},["city.viaduct.gaps"]={["en"]="Underside sections to revisit, measured from the west end: {0}",["pt"]="Trechos da face inferior a revisitar, medidos da extremidade oeste: {0}"},["cq.error.vertical_reference_h_and_orthometric_H_swapped"]={["en"]="Ellipsoidal h and orthometric H are swapped. Correct the report and process the same upload again.",["pt"]="A altura elipsoidal h e a ortométrica H estão trocadas. Corrija o relatório e reprocesse o mesmo lote."},["cq.error.vertical_reference_tolerance_exceeded"]={["en"]="At least one height differs by more than 0.02 m. Check the height labels and the h − N calculation.",["pt"]="Pelo menos uma altura difere mais de 0,02 m. Confira os campos e o cálculo h − N."},["cq.viaduct_height_reference_valid"]={["en"]="Both heights match for all three controls.",["pt"]="As duas alturas coincidem nos três controles."}}
local controls={{["id"]="V01",["h_m"]=100.8,["n_g_m"]=11.2235},{["id"]="V02",["h_m"]=101,["n_g_m"]=11.2815},{["id"]="V03",["h_m"]=101.2,["n_g_m"]=11.3395}}
local cases={
    {["id"]="no-review"},
    {["id"]="cloud-pass-heights-incomplete",["review"]={["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.4,["worst"]=0.14,["relative"]=0.079,["cloud_passed"]=true,["height_reason"]="city.viaduct.incomplete_heights",["missing_offsets_m"]={}}},
    {["id"]="cloud-pass-heights-swapped",["review"]={["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.4,["worst"]=0.14,["relative"]=0.079,["cloud_passed"]=true,["height_reason"]="cq.error.vertical_reference_h_and_orthometric_H_swapped",["missing_offsets_m"]={}}},
    {["id"]="cloud-pass-height-tolerance",["review"]={["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.4,["worst"]=0.14,["relative"]=0.079,["cloud_passed"]=true,["height_reason"]="cq.error.vertical_reference_tolerance_exceeded",["missing_offsets_m"]={}}},
    {["id"]="cloud-fail-form-valid",["review"]={["covered"]=44,["total"]=50,["fraction"]=0.88,["density"]=5.1,["worst"]=0.18,["relative"]=0.081,["cloud_passed"]=false,["height_reason"]="cq.viaduct_height_reference_valid",["missing_offsets_m"]={0,2,18,22,24,98}}},
    {["id"]="cloud-fail-form-swapped",["review"]={["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.4,["worst"]=0.201,["cloud_passed"]=false,["height_reason"]="cq.error.vertical_reference_h_and_orthometric_H_swapped",["missing_offsets_m"]={}}},
    {["id"]="both-reports-valid-display-only",["review"]={["covered"]=50,["total"]=50,["fraction"]=1,["density"]=6.4,["worst"]=0.14,["relative"]=0.079,["cloud_passed"]=true,["height_reason"]="cq.viaduct_height_reference_valid",["missing_offsets_m"]={}}}
}
local VALID="cq.viaduct_height_reference_valid"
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
        local v=args[tonumber(i)+1]
        local p=fmt:match("^:P(%d+)$")
        if p then return number(100*v,p,lang).."%" end
        p=fmt:match("^:F(%d+)$")
        if p then return number(v,p,lang) end
        return tostring(v)
    end))
end
local function ids() local a={};for _,c in ipairs(cases) do a[#a+1]=c.id end;return a end
local function form(lang)
    if lang~="en" and lang~="pt" then return nil end
    local out={instructions=cue(lang,"city.viaduct.height_instructions"),
        h_label=cue(lang,"city.viaduct.h"),H_label=cue(lang,"city.viaduct.big_h"),rows={}}
    for _,c in ipairs(controls) do
        local args={c.id,c.h_m,c.n_g_m}
        out.rows[#out.rows+1]={args=args,text=render(cue(lang,"city.viaduct.control"),args,lang)}
    end
    return out
end
local function read(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    for _,c in ipairs(cases) do
        if c.id==id then
            local r=c.review
            local out={id=id,revisit_ranges={}}
            if r then
                out.report_args={r.covered,r.total,r.fraction,r.density,r.worst,r.relative,r.height_reason}
                out.report_text=render(cue(lang,"city.viaduct.report"),{r.covered,r.total,r.fraction,r.density,
                    metres(r.worst,lang),metres(r.relative,lang),cue(lang,r.height_reason)},lang)
                if not r.cloud_passed then
                    out.feedback="city.viaduct.cloud_rework"
                    local seen,labels={},{}
                    for _,offset in ipairs(r.missing_offsets_m) do
                        local start=math.floor(offset/20)*20
                        if not seen[start] then
                            seen[start]=true;out.revisit_ranges[#out.revisit_ranges+1]={start,start+20}
                            labels[#labels+1]=start.."–"..(start+20).." m"
                        end
                    end
                    if #labels>0 then out.revisit_text=render(cue(lang,"city.viaduct.gaps"),{table.concat(labels,", ")},lang) end
                elseif r.height_reason~=VALID then
                    out.feedback=r.height_reason
                end
                if out.feedback then out.feedback_text=cue(lang,out.feedback) end
            end
            return out
        end
    end
    return nil
end
GSA.originalViaductOfficePresentation={ids=ids,read=read,cue=cue,form=form}
local function tell(p,s)
    for line in s:gmatch("[^\n]+") do outputChatBox("[GSA Viaduct Office] "..line,p,190,220,200,false) end
end
addCommandHandler("gsaviaductdisplay",function(player,_,lang,id,extra)
    if not isElement(player) or getElementType(player)~="player" then return end
    lang=lang or "en";id=id or "list"
    if extra or (lang~="en" and lang~="pt") then return tell(player,"/gsaviaductdisplay [en|pt] [list|form|case-id]") end
    local pt=lang=="pt"
    if id=="list" then
        tell(player,pt and "Exemplos preparados, não dados atuais:" or "Prepared examples, not current data:")
        for _,name in ipairs(ids()) do tell(player,name) end
        return
    end
    if id=="form" then
        local f=form(lang)
        tell(player,pt and "Referência original do formulário; não envia uma resposta." or "Original form reference; does not submit an answer.")
        tell(player,f.instructions)
        for _,r in ipairs(f.rows) do tell(player,r.text.." · "..f.h_label..": ____ · "..f.H_label..": ____") end
        return
    end
    local row=read(lang,id)
    if not row then return tell(player,"/gsaviaductdisplay [en|pt] [list|form|case-id]") end
    tell(player,pt and "Exemplo preparado: apresentação, não aprovação ou pagamento." or "Prepared example: display, not approval or payment.")
    if not row.report_text then return tell(player,pt and "Sem revisão de escritório neste exemplo." or "No Office review in this example.") end
    tell(player,row.report_text)
    if row.revisit_text then tell(player,row.revisit_text) end
    if row.feedback_text then tell(player,row.feedback_text) end
end)
