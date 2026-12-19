-- Read-only Geopédia examples, reconciled with the shared reference.
local S = GSA.science
local A = {500000, 7400000, 112.5}
local B = {500100, 7400200, 112.5}
local language = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local text = {
    frame = {
        en = {'São Datum Local Frame & Map Projections',
            'The fictional ENU datum has no EPSG code. Subtract the origin before using scene coordinates.',
            'Invented examples: A offset [%.1f, %.1f, %.1f] m; B offset [%.1f, %.1f, %.1f] m.'},
        pt = {'Frame Local de São Datum e Projeções',
            'O datum ENU fictício não tem código EPSG. Subtraia a origem antes de usar coordenadas da cena.',
            'Exemplos inventados: A local [%.1f, %.1f, %.1f] m; B local [%.1f, %.1f, %.1f] m.'},
    },
    heights = {
        en = {'Ellipsoidal (h) vs Orthometric (H) Heights',
            'Invented points; ellipsoidal height h is %.3f m at both A and B.',
            'A: Ng = %.3f m, H = %.3f m. B: Ng = %.3f m, H = %.3f m.',
            'H = h - Ng. B is %.3f m lower in H even though the local upward offsets are equal.'},
        pt = {'Altitudes Elipsoidal (h) e Ortométrica (H)',
            'Pontos inventados; a altura elipsoidal h é %.3f m tanto em A quanto em B.',
            'A: Ng = %.3f m, H = %.3f m. B: Ng = %.3f m, H = %.3f m.',
            'H = h - Ng. B é %.3f m mais baixo em H, mesmo com os deslocamentos verticais locais iguais.'},
    },
    coverage = {
        en = {'Coverage & Field vs Official QC',
            'Green on the field map is provisional. The Office counts distinct, valid cells on useful support.',
            'Prepared HIST-01 example: 76/80 cells (95%), but only 19/20 facades have valid image evidence.',
            'Area passes; the separate required-facade check fails. Neither result alone approves a contract.'},
        pt = {'Cobertura de Campo vs CQ Oficial',
            'Verde no mapa de campo é provisório. O escritório conta células válidas e distintas na área útil.',
            'Exemplo preparado de HIST-01: 76/80 células (95%), mas só 19/20 fachadas têm evidência fotográfica válida.',
            'A área passa; a verificação de fachadas exigidas falha. Nenhum resultado isolado aprova o contrato.'},
    },
    checks = {
        en = {'Control Targets vs Independent Checkpoints',
            'Control observations fit the solution. Independent checks test it after fitting.',
            'A point used as control cannot also count as an independent check. No mission references are disclosed here.'},
        pt = {'Pontos de Controle vs Checkpoints Independentes',
            'Observações de controle ajustam a solução. Pontos independentes verificam o resultado depois do ajuste.',
            'Um ponto usado no ajuste não pode ser verificação independente. Nenhuma referência da missão é revelada aqui.'},
    },
}

local function tell(player, line)
    outputChatBox('[GSA Geopédia] ' .. line, player)
end

addCommandHandler('gsageopedia', function(player, _, topic, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local key = topic and topic:lower()
    local selected = locale and language[locale:lower()] or nil
    if extra or not text[key] or (locale and not selected) then
        tell(player, '/gsageopedia <frame|heights|checks|coverage> [en|pt]')
        return
    end
    local lines = text[key][selected or 'en']
    tell(player, lines[1])
    if key == 'frame' then
        local first, second = S.to_engine(A), S.to_engine(B)
        tell(player, lines[2])
        tell(player, lines[3]:format(first[1], first[2], first[3], second[1], second[2], second[3]))
    elseif key == 'heights' then
        local ag, ah = S.heights(A)
        local bg, bh = S.heights(B)
        tell(player, lines[2]:format(A[3]))
        tell(player, lines[3]:format(ag, ah, bg, bh))
        tell(player, lines[4]:format(ah - bh))
    elseif key == 'coverage' then
        for index = 2, #lines do tell(player, lines[index]) end
    else
        tell(player, lines[2])
        tell(player, lines[3])
    end
end)
