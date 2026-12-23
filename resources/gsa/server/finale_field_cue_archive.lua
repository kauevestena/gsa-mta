-- Original bilingual HIST-11 cues; no live survey, clock, unlock or career state.
local cues={
    {id="city.finale.field_brief",kind="briefing",en="Survey the marked road strip in each district with the Van. Start at S, center the Van between the yellow lines, and turn on LiDAR (L). The downward camera records automatically. Stop on that district’s blue U pad and upload from the tablet before moving on. Submit at the office within 24 in-game hours to avoid a penalty. The contract expires after 30 hours.",pt="Levante a faixa viária marcada em cada região com a van. Comece em S, centralize a van entre as linhas amarelas e ligue o LiDAR (L). A câmera voltada para baixo registra automaticamente. Pare na base azul U da própria região e descarregue pelo tablet antes de seguir. Entregue no escritório em até 24 horas do jogo para evitar multa. O contrato expira após 30 horas."},
    {id="city.finale.office_help",kind="instruction",en="Upload each strip on its own pad before running the office review. Every district must pass its engineering checks.",pt="Descarregue cada faixa na própria base antes de processar no escritório. Todas as regiões precisam passar nos controles de engenharia."},
    {id="city.finale.collection",kind="status",en="Districts uploaded {0}/{1} · Buffer: {2}",pt="Regiões descarregadas {0}/{1} · Memória: {2}"},
    {id="city.finale.empty_buffer",kind="status_label",en="empty",pt="vazia"},
    {id="city.finale.sector_report",kind="status",en="{0} · {1}. LiDAR coverage {2}% · density {3} pts/m² · checkpoint RMSE {4} m. Profile coverage {5}% · elevation RMSE {6} m · crossfall RMSE {7}% · rut RMSE {8} mm · roughness RMSE {9} m/km.",pt="{0} · {1}. Cobertura LiDAR {2}% · densidade {3} pts/m² · RMSE nos pontos de checagem {4} m. Cobertura do perfil {5}% · RMSE altimétrico {6} m · RMSE da declividade transversal {7}% · RMSE da trilha de roda {8} mm · RMSE da irregularidade {9} m/km."},
    {id="city.finale.passed",kind="review_label",en="Passed",pt="Aprovado"},
    {id="city.finale.rework",kind="review_label",en="Resurvey this strip",pt="Recoletar esta faixa"},
    {id="city.finale.waiting_upload",kind="review_label",en="Awaiting upload",pt="Aguardando descarga"},
    {id="city.finale.upload_first",kind="instruction",en="Stop the Van at the blue upload pad for the district in the buffer and upload there.",pt="Pare a van na base azul da região indicada na memória e descarregue os dados ali."},
    {id="city.finale.upload_required",kind="instruction",en="An upload is required from each of the four districts.",pt="É preciso descarregar os dados de cada uma das quatro regiões."},
    {id="city.finale.review_required",kind="instruction",en="Review the four district reports at the office and resurvey any strips that failed.",pt="Consulte os quatro laudos no escritório e refaça o levantamento das faixas reprovadas."},
    {id="city.finale.point_view",kind="display_label",en="City point cloud (visual filter)",pt="Cidade em nuvem de pontos (filtro visual)"},
    {id="city.finale.due",kind="status",en="Due in {0} h",pt="Prazo em {0} h"},
    {id="city.finale.expiry",kind="status",en="Expires in {0} h",pt="Expira em {0} h"}
}
local groups={briefing={1,2},collection={3,4,9,10},review={5,6,7,8,11,12},calendar={13,14}}
local function archive(language,group)
    if (language~='en' and language~='pt') or not groups[group] then return nil end
    local out={}
    for _,i in ipairs(groups[group]) do
        local c=cues[i];out[#out+1]={id=c.id,kind=c.kind,text=c[language]}
    end
    return out
end
GSA.finaleFieldCueArchive={read=archive}
local function tell(player,text) outputChatBox('[GSA Finale Archive] '..text,player,190,220,200,false) end
addCommandHandler('gsafinalefield',function(player,_,language,group,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    language=language or 'en';group=group or 'briefing'
    local rows=not extra and archive(language,group) or nil
    if not rows then return tell(player,'/gsafinalefield [en|pt] [briefing|collection|review|calendar]') end
    local pt=language=='pt'
    tell(player,pt and 'O Grande Levantamento · HIST-11: arquivo do jogo original, não estado atual.'
        or 'The Great Survey · HIST-11: original game archive, not current state.')
    tell(player,pt and 'Teclas e locais são do original. Modelos não são medições, relógio, aprovações ou desbloqueios.'
        or 'Keys and locations describe the original. Templates are not measurements, clock values, approvals or unlocks.')
    for _,row in ipairs(rows) do
        local template=row.kind=='status' or row.kind=='status_label' or row.kind=='review_label' or row.kind=='display_label'
        tell(player,(template and (pt and '[Modelo] ' or '[Template] ') or '')..row.text)
    end
end)
