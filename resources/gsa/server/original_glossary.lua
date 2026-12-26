-- Exact source terminology: gsa-spec 417a876f4224809d1b6415c5a541221f485927ae
-- fixtures/original-bilingual-glossary/0.1.0/glossary.csv.
-- This command is a private reading reference, not a campaign award.
local rows = {
    {"facade", "fachada", "facade", "Superfície externa de um edifício a ser observada.", "External building surface to be observed.", "Usar em contratos e nomes das feições."},
    {"camera", "câmera", "camera", "Sensor que registra imagens por exposição.", "Sensor that captures images during an exposure.", "Não chamar uma imagem de ponto medido."},
    {"gnss", "GNSS", "GNSS", "Sistema global de navegação por satélite.", "Global navigation satellite system.", "Manter a sigla nos dois idiomas."},
    {"coverage", "cobertura", "coverage", "Fração da superfície exigida observada com qualidade suficiente.", "Fraction of required surface observed with sufficient quality.", "Distinguir cobertura provisória de campo do resultado oficial do CQ."},
    {"quality_control", "controle de qualidade", "quality control", "Verificação das exigências do contrato no produto processado.", "Verification of contract requirements in the processed product.", "Sigla de interface CQ em PT-BR e QC em EN-US."},
    {"observation", "observação", "observation", "Medida disponível ao estimador com erros e limitações.", "Measurement available to the estimator with errors and limitations.", "Não confundir com a referência verdadeira reservada à avaliação."},
    {"datum", "datum", "datum", "Referência que dá significado às coordenadas.", "Reference that gives coordinates their meaning.", "O datum de São Datum é fictício e não possui código EPSG."},
    {"height", "altura", "height", "Distância vertical relativa à referência indicada.", "Vertical distance relative to the stated reference.", "Explicitar a referência quando houver altitude ou altura ortométrica."},
    {"privacy", "privacidade", "privacy", "Conformidade do produto com máscaras e restrições aplicáveis.", "Product compliance with applicable masks and restrictions.", "Exigência obrigatória de entrega e não bônus de qualidade."},
    {"overlap", "sobreposição", "overlap", "Fração da área ou superfície compartilhada entre quadros consecutivos.", "Fraction of target surface shared between consecutive camera frames.", "Velocidade alta reduz sobreposição e compromete reconstrução."},
    {"exposure_blur", "arrasto de exposição", "exposure blur", "Deslocamento da imagem durante o tempo de exposição causada pelo movimento.", "Image smear occurring during exposure time caused by camera motion.", "Noite e velocidade alta amplificam arrasto e ruído na imagem."},
    {"control_vs_check", "controle e checagem", "control vs check", "Pontos de controle auxiliam o ajuste e checkpoints independentes validam o CQ.", "Control points support adjustment while independent checkpoints validate QC.", "Nunca misturar pontos de controle e checagem no estimador."},
    {"dgnss", "DGNSS", "DGNSS", "GNSS diferencial usando correções de estação-base para reduzir erro correlacionado.", "Differential GNSS applying base-station corrections to reduce correlated error.", "Limitado por janela operacional e descorrelação de 0.02 m/km na linha de base."},
    {"projection", "projeção cartográfica", "map projection", "Transformação matemática da superfície curva terrestre para o plano.", "Mathematical transformation from curved Earth surface to a plane.", "Nenhuma projeção cartográfica preserva simultaneamente área e forma e distância e direção."},
    {"lever_arm", "braço de alavanca", "lever arm", "Vetor entre a origem do veículo e o sensor.", "Vector from the body origin to the sensor.", "Usar a expressão inglesa entre parênteses na primeira ocorrência."},
    {"boresight", "boresight", "boresight", "Orientação relativa de montagem do sensor.", "Relative sensor mounting orientation.", "Distinguir montagem física da estimada."},
    {"time_sync", "sincronização temporal", "time synchronization", "Alinhamento dos relógios do sensor e da trajetória.", "Alignment of sensor and trajectory clocks.", "Offset estimado em segundos."},
    {"imu", "IMU", "IMU", "Unidade de medição inercial.", "Inertial measurement unit.", "Acelerômetros e giroscópios fornecem observações."},
    {"ins", "navegação inercial", "inertial navigation", "Navegação por integração de observações inerciais.", "Navigation by integration of inertial observations.", "Explicitar a simplificação do filtro de seis estados."},
    {"dmi", "DMI", "DMI", "Instrumento de medição de distância e velocidade longitudinal.", "Instrument measuring distance and longitudinal speed.", "Derrapagem e escala afetam a observação."},
    {"zupt", "atualização de velocidade zero", "zero-velocity update", "Atualização do filtro após evidência observada de parada.", "Filter update after observed evidence of a stop.", "Manter a sigla ZUPT."},
    {"rtk", "RTK", "RTK", "Solução GNSS corrigida em tempo real no modelo didático.", "Real-time corrected GNSS solution in the teaching model.", "Não simula portadora RF."},
    {"ppk", "PPK", "PPK", "Correção pós-processada com log temporal compatível da base.", "Postprocessed correction with a compatible time-stamped base log.", "Nunca exibir PPK como solução em tempo real."},
    {"lidar", "LiDAR", "LiDAR", "Sensor de distâncias observadas por pulsos e direções.", "Sensor of observed ranges from pulses and directions.", "Distinguir amostras originais e prévia de exibição."},
    {"density", "densidade de pontos", "point density", "Retornos válidos distintos por área útil de suporte.", "Distinct valid returns per useful support area.", "Unidade pontos/m² e cálculo por célula."},
    {"occlusion", "oclusão", "occlusion", "Bloqueio da linha de visada até uma superfície.", "Blocked line of sight to a surface.", "Não equivale a ausência física da superfície."},
    {"multiple_returns", "múltiplos retornos", "multiple returns", "Mais de um retorno ordenado do mesmo pulso.", "More than one ordered return from the same pulse.", "Não confundir retorno com uma nova emissão."},
    {"rmse", "RMSE", "RMSE", "Raiz da média dos quadrados dos erros de checagem.", "Root mean square of check errors.", "Separar RMSE absoluto e resíduo relativo entre passadas."},
    {"calibration", "calibração", "calibration", "Estimativa de parâmetros a partir de observações conhecidas.", "Parameter estimation from known observations.", "Preservar dados independentes de validação."},
    {"uncertainty", "incerteza", "uncertainty", "Dispersão descrita pelo modelo do estimador.", "Dispersion described by the estimator model.", "Não é o erro verdadeiro observado."},
    {"attention", "atenção territorial", "territory attention", "Pontuação de reação territorial à atividade de captura.", "Territory reaction score to capture activity.", "Pontuação não é uma ação hostil em execução."},
}
local by_id = {}
for _, row in ipairs(rows) do by_id[row[1]] = row end

local contexts = {
    overlap = {
        en = 'The original larger-footprint denominator applies; missing geometry is not measured zero.',
        pt = 'Usa-se o denominador da maior pegada; falta de geometria não é zero medido.',
    },
    dgnss = {
        en = '0.02 m/km describes the original rental-base residual model, not a universal error or new RTK condition.',
        pt = '0,02 m/km descreve o modelo original de resíduo da base alugada, não erro universal ou nova condição RTK.',
    },
    density = {
        en = 'Generic definition only; no grid selection, article unlock or acceptance threshold is implied.',
        pt = 'Apenas definição genérica; não escolhe grade, desbloqueia artigo nem define limite de aceitação.',
    },
}
local function tell(player, line)
    outputChatBox('[GSA Geopédia] ' .. line, player)
end
local languages = {en='en', ['en-us']='en', pt='pt', ['pt-br']='pt'}
local function list(player, locale)
    tell(player, '/gsaglossary [term_id|list] [en|pt]')
    for first = 1, #rows, 8 do
        local ids = {}
        for i = first, math.min(first+7,#rows) do ids[#ids+1]=rows[i][1] end
        tell(player, table.concat(ids, ' | '))
    end
    tell(player, locale=='pt' and 'Consulta de referência; nenhum progresso ou item é concedido.'
        or 'Reference reading only; no progress or item is awarded.')
end
addCommandHandler('gsaglossary', function(player, _, term, locale, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local key = type(term)=='string' and term:lower() or 'list'
    local lang = locale==nil and 'en' or (type(locale)=='string' and languages[locale:lower()] or nil)
    if select('#',...)>0 or not lang or key=='list' or not by_id[key] then
        list(player,lang or 'en')
        return
    end
    local row = by_id[key]
    local pt = lang=='pt'
    tell(player, row[pt and 2 or 3])
    tell(player, row[pt and 4 or 5])
    -- The original note is Portuguese, not an invented English translation.
    tell(player, (pt and 'Nota original: ' or 'Original usage note (PT-BR): ') .. row[6])
    if contexts[key] then tell(player, contexts[key][lang]) end
    tell(player, pt and 'Consulta de referência; nenhum progresso ou item é concedido.'
        or 'Reference reading only; no progress or item is awarded.')
end)
