-- Read-only Geopédia examples, reconciled with the shared reference.
local S, Camera = GSA.science, GSA.camera
local A = {500000, 7400000, 112.5}
local B = {500100, 7400200, 112.5}
local language = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local text = {
    -- Original wording alongside the existing, separately runnable frame and height examples.
    ["frame-height-note"] = {
        en = {
            "São Datum Local Frame & Map Projections",
            "Keeping internal math in double ENU avoids float jitter around 7,400,000 m North.",
            "Right-handed ENU metres (E0=500000, N0=7400000, h0=100) decoupled cleanly from Godot scene coordinates.",
            "Fictitious local engineering frame without real EPSG linkage outside synthetic GeoJSON export.",
            "Ellipsoidal (h) vs Orthometric (H) Heights",
            "Subtracting didactic geoid undulation N cleanly distinguishes GNSS height h from orthometric elevation H.",
            "H = h - Ng in metres with spatially varying synthetic undulation Ng.",
            "Linear inclined geoid plane for teaching rather than global spherical harmonics.",
            "The teaching points both have 12.5 m local up, but H is 102.500 m at A and 102.300 m at B. This reading changes no coordinates.",
        },
        pt = {
            "Frame Local de São Datum e Projeções",
            "Manter simulações internas em ENU double evita perda de precisão perto de 7.400.000 m Norte.",
            "Metros ENU dextro (E0=500000, N0=7400000, h0=100) separados das coordenadas locais da Godot.",
            "Datum didático fictício sem vinculação EPSG real fora de exportações GeoJSON sintéticas.",
            "Altitudes Elipsoidal (h) e Ortométrica (H)",
            "Subtrair a ondulação geoidal N diferencia altura geométrica GNSS h da altitude ortométrica H.",
            "H = h - Ng em metros com ondulação sintética espacialmente variável Ng.",
            "Superfície geoidal inclinada didática sem harmônicos esféricos globais.",
            "Os pontos têm 12,5 m de altura local, mas H vale 102,500 m em A e 102,300 m em B. Esta consulta não altera coordenadas.",
        },
    },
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
    -- Original Geopédia archive. Distinguish unavailable support from measured zero without evaluating a route.
    ["overlap-note"] = {
        en = {
            "Consecutive Frame Overlap",
            "Cruising fast on a scooter spaces consecutive footprints farther apart, dropping below 60% overlap.",
            "Ratio (0-1) of consecutive footprint intersection on the target support plane.",
            "Planar nominal-distance approximation; missing plane geometry fails explicitly rather than assuming 100% overlap.",
            "Two prepared footprints of 24 m² and 16 m² share 12 m². The result is 50%, not 75%, because the larger footprint is the denominator.",
            "Valid disjoint footprints give 0%. Missing a footprint means insufficient geometry, not a measured 0%.",
            "This is a reading example, not a live survey or an acceptance rule for other missions.",
        },
        pt = {
            "Sobreposição Entre Quadros Consecutivos",
            "Velocidade elevada na motoneta afasta quadros consecutivos e reduz a sobreposição abaixo de 60%.",
            "Razão (0-1) da interseção de footprints no plano de apoio alvo.",
            "Aproximação planar na distância nominal; falta de geometria falha explicitamente sem assumir 100%.",
            "Duas pegadas didáticas de 24 m² e 16 m² compartilham 12 m². O resultado é 50%, não 75%, pois o denominador é a maior pegada.",
            "Pegadas válidas e separadas dão 0%. Se faltar uma pegada, falta geometria; não foi medido 0%.",
            "É um exemplo de leitura, não um levantamento em curso nem um critério de aceitação para outras missões.",
        },
    },
    overlap = {
        en = {'Consecutive Frame Overlap',
            'Invented 10 m by 2 m footprints at 2 Hz. Shared area is divided by the larger footprint.',
            '6 m/s: %.0f%%. 8 m/s: %.0f%%. 10 m/s: %.0f%%. The original scooter uses 60%% on required strips.',
            'A missing footprint means insufficient geometry, not zero measured overlap. This is not a universal mission gate.'},
        pt = {'Sobreposição Entre Quadros Consecutivos',
            'Pegadas fictícias de 10 m por 2 m a 2 Hz. Divida a área comum pela área da maior pegada.',
            '6 m/s: %.0f%%. 8 m/s: %.0f%%. 10 m/s: %.0f%%. A motoneta original usa 60%% nas faixas exigidas.',
            'Sem uma das pegadas, falta geometria; isso não é sobreposição medida igual a zero nem um critério de toda missão.'},
    },
    ["dgnss-sky"] = {
        en = {
            "GNSS Sky Visibility & DGNSS Corrections",
            "Deep urban alleys raise DOP, while renting a local base removes correlated drift during narrow canyon runs.",
            "Metres RMSE with +0.02 m/km baseline decorrelation and strict base operating time windows.",
            "Synthetic sky-occlusion grid (10 m cells) and single-frequency DGNSS model without full atmospheric tomography.",
            "At 3 km horizontal separation, the original residual has 0.06 m standard deviation per component; it is not a fixed RMSE addition.",
            "A base can cancel shared drift while +0.30 m of local multipath remains. The 100–160 s window includes both ends, but does not ensure a correction.",
        },
        pt = {
            "Visibilidade de Céu GNSS e Correção DGNSS",
            "Corredores urbanos estreitos elevam o DOP, enquanto alugar estação-base remove deriva correlacionada.",
            "RMSE em metros com descorrelação de 0,02 m/km e janela contratada de operação da base.",
            "Grade sintética de oclusão de céu (células de 10 m) e DGNSS simplificado sem tomografia atmosférica.",
            "A 3 km de separação horizontal, o resíduo original tem desvio padrão de 0,06 m por componente; não é soma fixa ao RMSE.",
            "A base cancela a deriva comum, mas resta +0,30 m de multicaminhamento local. A janela de 100–160 s inclui os extremos, sem garantir correção.",
        },
    },
    ["territory-meter"] = {
        en = {
            "Territory attention",
            "Active capture attracts attention in a zone; disguise and Calm City change the response. The map shows values from each territory tracker.",
            "Score from 0 to 100; levels change at 20, 40, 60, 80 and 100. Actions have a minimum 30 s cooldown and at least 3 s warning.",
            "Score is not an action in progress. Calm City or a calm contract suppresses hostile actions even if recorded attention remains.",
            "Display example: 59.99 is level 2; exactly 60 is level 3.",
            "A recorded 60 can still show level 3 in Calm City while interruptions are suppressed. Neither the meter nor this reading supplies survey permission.",
        },
        pt = {
            "Atenção territorial",
            "Captura ativa chama atenção na zona; disfarce e Cidade calma alteram a resposta. O mapa mostra valores do rastreador de cada território.",
            "Pontuação de 0 a 100; os níveis mudam em 20, 40, 60, 80 e 100. Ações têm intervalo mínimo de 30 s e aviso de pelo menos 3 s.",
            "Pontuação não é ameaça em execução. Cidade calma ou contrato tranquilo suprime ações hostis mesmo que reste atenção registrada.",
            "Exemplo no mapa: 59,99 fica no nível 2; exatamente 60 fica no nível 3.",
            "Um valor registrado de 60 ainda pode indicar nível 3 na Cidade calma, mesmo com interrupções suprimidas. O indicador e a leitura não concedem permissão de levantamento.",
        },
    },
    ["checks-note"] = {
        en = {
            "Control Targets vs Independent Checkpoints",
            "Sidewalk surveys let your estimator use control targets while hidden QC checkpoints score true accuracy.",
            "RMSE (m) over independent checkpoints strictly excluded from adjustment.",
            "Fixed survey control uncertainty; zero oracle truth is exposed to estimators outside didactic replay.",
            "Fit a −0.20 m East shift using the declared control alone. Three withheld checks then give 0.245 m RMSE.",
            "Reusing the second check can make the number look like 0.173 m. Only two checks are still independent, so independent RMSE is insufficient.",
        },
        pt = {
            "Pontos de Controle vs Checkpoints Independentes",
            "Nas calçadas, alvos de controle apoiam o ajuste enquanto checkpoints ocultos auditam o erro real.",
            "RMSE (m) medido em checkpoints estritamente excluídos da estimação.",
            "Verdade isolada do estimador; visível apenas no overlay didático de replay.",
            "Ajuste um deslocamento de −0,20 m em Este só com o alvo de controle. Três checkpoints reservados dão 0,245 m de RMSE.",
            "Reutilizar o segundo checkpoint pode aparentar 0,173 m. Restam apenas dois independentes: não há evidência suficiente para um RMSE independente.",
        },
    },
    -- Preserve the original archive without changing the existing coverage lesson or Office rules.
    ["coverage-note"] = {
        en = {
            "Coverage & Field vs Official QC",
            "Green sectors on your tablet show tentative shots while clipped office cells grade contract approval.",
            "Dimensionless fraction (0-100%) on clipped useful surface; partial edges cannot fake 100% completion.",
            "Field heatmaps ignore lens blur, unmasked privacy faces, and unconfirmed triangles until office processing.",
            "Prepared HIST-01 evidence: 76/80 valid cells, or 304/320 m² (95%). The 90% area gate passes.",
            "Only 19/20 required facades have valid evidence. Area passes, facade inventory fails. This reading neither assesses photos nor approves a delivery.",
        },
        pt = {
            "Cobertura de Campo vs CQ Oficial",
            "Setores verdes no mapa indicam cobertura provisória; células recortadas no escritório definem o CQ.",
            "Fração adimensional (0-100%) sobre superfície útil; bordas vazias não inflam cobertura.",
            "O mapa de campo não substitui verificação de arrasto, privacidade e triangulação confirmada.",
            "Exemplo de HIST-01: 76/80 células válidas, ou 304/320 m² (95%). O critério de área de 90% passa.",
            "Só 19/20 fachadas exigidas têm evidência válida. A área passa, o inventário falha. A leitura não avalia fotos nem aprova entregas.",
        },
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
    parallax = {
        en = {'Two Views and Parallax',
            'First view: 0/1 points. A single ray gives a direction, not a distance.',
            'Same camera position: %d/1 points. Another photo does not add a new angle.',
            'Move 3 m sideways: %d/1 points. The forward rays meet at a usable angle.',
            'Use the smaller angle between sight lines (at least 5°). The point must be in front of both cameras.'},
        pt = {'Duas Vistas e Paralaxe',
            'Primeira vista: 0/1 pontos. Um único raio dá a direção, mas não a distância.',
            'Mesma posição da câmera: %d/1 pontos. Outra foto não acrescenta um novo ângulo.',
            'Mova 3 m para o lado: %d/1 pontos. Os raios se cruzam à frente, com ângulo suficiente.',
            'Use o menor ângulo entre as visadas (pelo menos 5°). O ponto deve estar à frente das duas câmeras.'},
    },
    relative = {
        en = {'Sidewalk Width and Curb Height',
            'Width is horizontal. Signed curb height is the top elevation minus the foot elevation.',
            'Shift every point equally: width %.2f m, height %+.2f m. Combined error %.3f m.',
            'Put the top below the foot: width %.2f m, height %+.2f m. Error %.3f m exceeds %.2f m.',
            'Simulated relative checks only. Passing them would not approve a delivery.'},
        pt = {'Largura da Calçada e Altura da Guia',
            'A largura é horizontal. Para a altura com sinal, subtraia a cota do pé da cota do topo da guia.',
            'Desloque todos os pontos igualmente: largura %s m, altura %s m. Erro combinado %s m.',
            'Topo abaixo do pé da guia: largura %s m, altura %s m. Erro %s m supera %s m.',
            'Verificações relativas simuladas. Passar nelas não basta para aprovar uma entrega.'},
    },
    timing = {
        en = {'Time synchronization',
            'Read the pose at sensor time plus the estimated offset. No usable pose outside the recorded trajectory.',
            'Pose 0.02 s late: +0.20 m at 10 m/s; +0.10 m at 5 m/s.',
            'Mount estimated 0.20 m too far forward: +0.20 m at either speed.',
            'Invented straight passes with fixed heading. Equal error at one speed does not establish the cause.'},
        pt = {'Sincronização temporal',
            'Consulte a pose no tempo do sensor mais o offset estimado. Fora da trajetória registrada, não há pose utilizável.',
            'Pose consultada 0,02 s depois: +0,20 m a 10 m/s; +0,10 m a 5 m/s.',
            'Suporte estimado 0,20 m à frente do correto: +0,20 m nas duas velocidades.',
            'Passadas retas fictícias, com rumo fixo. Erros iguais em uma velocidade não identificam a causa.'},
    },
    -- Original Geopédia article, distinct from the two-speed exercise.
    ["timing-note"] = {
        en = {"Time synchronization",
            "A 0.02 s sensor-to-trajectory offset at 10 m/s shifts a point by approximately 0.20 m.",
            "Seconds; processing queries the pose at sensor time plus the estimated offset and interpolates position and attitude.",
            "Returns outside the trajectory interval are invalid. Constant speed alone cannot separate time offset from a longitudinal lever arm.",
            "Reference only. Reading this does not calibrate a sensor, validate a survey, or unlock a mission."},
        pt = {"Sincronização temporal",
            "Uma diferença de 0,02 s entre sensor e trajetória, a 10 m/s, desloca o ponto em aproximadamente 0,20 m.",
            "Segundos; o processamento consulta a pose no tempo do sensor mais o offset estimado e interpola posição e atitude.",
            "Fora do intervalo da trajetória, o retorno é inválido. Velocidade constante sozinha não separa offset temporal de braço longitudinal.",
            "Apenas referência. Ler este artigo não calibra um sensor, valida um levantamento nem libera uma missão."},
    },
    -- Original mentor dialogue archive, not an interaction with a live character.
    mentors = {
        en = {"São Datum campaign voices",
            "Dona Clara: Fresh coffee is brewed and contracts are posted; verify your rack calibration before rollout.",
            "Arnaldo: A hard curb bump shifts your extrinsics silently; run a bench calibration in the workshop.",
            "Inspector Bia: Checkpoints are blind references — never feed them into trajectory optimization.",
            "Original dialogue only. Reading it does not accept a job, calibrate equipment, or approve a survey."},
        pt = {"Vozes da campanha de São Datum",
            "Dona Clara: Café passado e fila de contratos aberta; confira as calibrações antes de sair.",
            "Arnaldo: Pancada forte no meio-fio muda o extrínseco sem avisar; rode a calibração na oficina.",
            "Inspetora Bia: Checkpoint é gabarito cego — nunca misture no ajustamento da trajetória.",
            "Diálogo original. Ler não aceita contrato, calibra equipamento nem aprova um levantamento."},
    },
    -- Original Geopédia reading only: no ZUPT detector, mission, or account access.
    ["dmi-zupt"] = {
        en = {
            "DMI and zero-velocity update",
            "DMI observes longitudinal speed. ZUPT uses a sensor-confirmed stop to update zero velocity.",
            "DMI in m/s; wet roads multiply its longitudinal variance by 25. ZUPT requires 2 s with speed <0.05 m/s, rotation <0.01 rad/s and gravity difference <0.1 m/s².",
            "A visually stopped vehicle is insufficient: without enough observed evidence the filter does not apply ZUPT. DMI also has scale error and slip.",
            "A velocity update does not fix position. This reference does not log a tunnel stop, unlock equipment, or approve a survey.",
        },
        pt = {
            "DMI e atualização de velocidade zero",
            "DMI observa velocidade longitudinal. ZUPT usa uma parada comprovada pelos sensores para atualizar velocidade zero.",
            "DMI em m/s; na pista molhada sua variância longitudinal é multiplicada por 25. ZUPT exige 2 s com velocidade <0,05 m/s, giro <0,01 rad/s e diferença da gravidade <0,1 m/s².",
            "Parar visualmente o veículo não basta: sem evidência observada suficiente, o filtro não aplica ZUPT. O DMI também sofre escala e derrapagem.",
            "A atualização não corrige a posição. O texto não registra uma parada no túnel, não libera equipamentos e não aprova o levantamento.",
        },
    },
    -- Prepared example only: the command starts no navigation sensors.
    ["navigation-start"] = {
        en = {
            "Navigation: starting the original city estimate",
            "An available GNSS fix and observed heading must share an epoch. A prior measured fix must be at most 1.00 physical second old. The spawn pose is not evidence.",
            "Prepared example: [100, 200, 5] m then [103, 201, 5] m, 1.00 s apart, gives [3, 1, 0] m/s in East/North/Up with heading at the latest fix.",
            "One fix cannot give velocity; a 1.01 s-old fix is stale. With two fresh positions but no current heading, the estimate still waits for heading.",
            "The stationary single-antenna car still needs heading. The dual-antenna van can observe heading while stopped, but still needs both positions.",
            "Reading this does not start sensors, obtain an RTK fix, change the shared timer, or approve a survey.",
        },
        pt = {
            "Navegação: início da estimativa original da cidade",
            "Posição GNSS e rumo observado na mesma época, mais uma posição anterior com até 1,00 segundo físico. O ponto inicial do veículo não serve.",
            "Exemplo preparado: [100, 200, 5] m e [103, 201, 5] m, com 1,00 s de intervalo, dão [3, 1, 0] m/s em Leste/Norte/vertical com rumo no último instante.",
            "Uma posição só não dá velocidade; uma posição de 1,01 s atrás é antiga demais. Com duas posições recentes mas sem rumo atual, a estimativa ainda espera o rumo.",
            "Parado, o carro de uma antena ainda precisa de rumo. A van de duas antenas observa rumo parada, mas ainda precisa das duas posições.",
            "Esta leitura não inicia sensores, não obtém RTK fixo, não muda o temporizador compartilhado nem aprova um levantamento.",
        },
    },
    -- Original city map as a reading, not the MTA client overlay.
    ["navigation-map"] = {
        en = {
            "Navigation: reading the original city map",
            "The triangle is the in-game vehicle; the diamond is the estimate. Its East/North ±1σ axes are model uncertainty, not a confidence ellipse or measured error.",
            "After initialization, the original diagnostic keeps up to 600 positions at 10 Hz. In the prepared 65 s example, it retains 5.1 through 65.0 s.",
            "Hiding the trail does not stop the sensors. Reloading clears the diagnostic trail but keeps saved observations.",
            "This reading does not start a navigation rig, create a live map or approve a survey.",
        },
        pt = {
            "Navegação: leitura do mapa original da cidade",
            "O triângulo é o veículo no jogo; o losango é a estimativa. Os eixos Leste/Norte de ±1σ são incertezas do modelo, não uma elipse de confiança nem erro medido.",
            "Após a inicialização, o diagnóstico original mantém até 600 posições a 10 Hz. No exemplo de 65 s, conserva as posições de 5,1 a 65,0 s.",
            "Ocultar o traçado não desliga os sensores. Recarregar limpa o traçado do diagnóstico, mas mantém as observações salvas.",
            "Esta leitura não inicia o sistema de navegação, não cria um mapa ao vivo nem aprova um levantamento.",
        },
    },
    -- Read-only explanation of the original city tablet; not an MTA scanner.
    ["lidar-preview"] = {
        en = {
            "LiDAR: what the city preview counts",
            "Nominal / scheduled primary rays/s: Kombi L4 1,000 / 1,000; Pickup L5 8,000 / 4,000; Van L6 16,000 / 4,000.",
            "The L6 preview picks 8 of 32 channels per azimuth. At 100 azimuths and 5 scans/s, it schedules 4,000 primary rays/s.",
            "The preview holds up to 18,000 display points. Hiding it stops adding points to the display buffer, not acquisition; existing display points are kept.",
            "These counts are not accepted returns, sampled density, storage limits, FPS or evidence of survey acceptance. This command does not run a scanner.",
        },
        pt = {
            "LiDAR: o que a prévia da cidade conta",
            "Raios primários nominais / programados por segundo: Kombi L4 1.000 / 1.000; Pickup L5 8.000 / 4.000; Van L6 16.000 / 4.000.",
            "A prévia L6 usa 8 de 32 canais por azimute. Com 100 azimutes e 5 varreduras/s, programa 4.000 raios primários/s.",
            "A prévia guarda até 18.000 pontos para exibição. Ocultá-la para de alimentar esse buffer, não a aquisição; os pontos que já estavam nele são mantidos.",
            "Essas contagens não são retornos aceitos, densidade, limite de armazenamento, FPS ou prova de aprovação. Este comando não aciona um scanner.",
        },
    },
    -- Original Geopédia lesson only; never invokes a scanner.
    ["lidar-returns"] = {
        en = {
            "LiDAR: multiple returns",
            "In transmissive vegetation, one pulse can reach multiple surfaces. Return number identifies the order within a pulse.",
            "The simulator permits up to three returns and stops below 0.1 energy, beyond range or at an opaque surface.",
            "This is a discrete material-and-energy model without a full waveform. The city preview does not establish multiple-return vegetation acquisition.",
            "Two vegetation surfaces at 4 m and 7 m leave 0.40 and 0.16 of the starting energy. Opaque ground at 11 m can give a third return. This example does not record a scan.",
        },
        pt = {
            "LiDAR: múltiplos retornos",
            "Na vegetação transmissiva, um pulso pode alcançar mais de uma superfície. Número de retorno identifica a ordem dentro do pulso.",
            "O simulador admite até três retornos e encerra com energia abaixo de 0,1, alcance excedido ou superfície opaca.",
            "É um modelo discreto de material e energia, sem forma de onda completa. A prévia urbana não comprova aquisição multirretorno de vegetação.",
            "Duas superfícies de vegetação a 4 m e 7 m deixam 0,40 e 0,16 da energia inicial. O solo opaco a 11 m pode dar o terceiro retorno. O exemplo não registra uma varredura.",
        },
    },
    -- Original text first; the shared timing note is separate.
    ["gnss-base"] = {
        en = {
            "Base, DGNSS, RTK and PPK",
            "Install a base on a known mark to correct common error. PPK reapplies the time-stamped base log to the office product.",
            "In the RTK model: sky openness ≥0.4 permits float; ≥0.7 for 10 s and a base within 2 km permit fix, with a compatible profile and available corrections.",
            "No RF carrier simulation. The base does not remove local multipath.",
            "PPK requires compatible logs and is never a live GNSS state. Without a connected base, the city reports autonomous GNSS.",
            "The first eligible sample starts the shared timer at zero; ten seconds must elapse after it.",
            "Missing sky evidence or loss of signal means unavailable, not autonomous.",
            "The original city description does not change that rule or make PPK a live state.",
        },
        pt = {
            "Base, DGNSS, RTK e PPK",
            "Instale uma base em marco conhecido para corrigir erro comum. PPK reaplica o log temporal da base ao produto no escritório.",
            "No modelo RTK: abertura de céu ≥0,4 permite float; ≥0,7 por 10 s e base a ≤2 km permitem fix, com perfil compatível e correções disponíveis.",
            "Sem simulação de portadora RF. A base não elimina multipath local.",
            "PPK exige logs compatíveis e nunca é um estado GNSS ao vivo. Sem base conectada, a cidade informa GNSS autônomo.",
            "A primeira amostra elegível inicia o temporizador compartilhado em zero; dez segundos precisam decorrer a partir dela.",
            "Sem evidência de céu ou com perda de sinal, a solução fica indisponível, não autônoma.",
            "A descrição da cidade original não altera essa regra nem torna o PPK um estado ao vivo.",
        },
    },
    -- Original diagnostic reference; no live navigation or product changes.
    ["imu-ins"] = {
        en = {
            "IMU and inertial navigation",
            "In the navigation domain, the gyroscope integrates attitude and observed acceleration drives the position and velocity filter through GNSS outages.",
            "Acceleration in m/s² and rotation in rad/s; bias and random walk accumulate drift. Game local gravity: 9.80665 m/s².",
            "The teaching filter has six translational states and complementary attitude; it is not a full commercial INS.",
            "The city connects an observed diagnostic; photos and cloud still use ideal poses.",
            "Teaching example: +0.01 rad/s without a heading correction gives +0.05 rad after 5 s and +0.10 rad after 10 s.",
            "The original city diagnostic is not a shared reconstruction rule.",
        },
        pt = {
            "IMU e navegação inercial",
            "No domínio de navegação, giroscópio integra atitude e aceleração observada alimenta o filtro de posição e velocidade durante interrupções GNSS.",
            "Aceleração em m/s² e rotação em rad/s; bias e passeio aleatório acumulam deriva. Gravidade local do jogo: 9,80665 m/s².",
            "O filtro didático tem seis estados de translação e atitude complementar; não é um INS comercial completo.",
            "A cidade conecta um diagnóstico observado; fotos e nuvem ainda usam poses ideais.",
            "Exemplo didático: +0,01 rad/s sem correção de rumo resulta em +0,05 rad após 5 s e +0,10 rad após 10 s.",
            "O diagnóstico da cidade original não é uma regra de reconstrução compartilhada.",
        },
    },
    -- Original absolute-accuracy reference; no new estimator or delivery gate.
    ["rmse"] = {
        en = {
            "RMSE and independent checks",
            "Compare estimated positions with independent check references. Points used in adjustment do not replace checkpoints.",
            "Absolute RMSE in metres: square root of the mean squared 3D distances. The game requires at least three matches and distribution across the area.",
            "Without sufficient matches the result is insufficient, never zero. Filter sigma and inter-pass residual are not the same as absolute RMSE.",
            "Teaching example: independent 3D errors of 0.30, 0.40 and 0.20 m give 0.311 m RMSE. A common vertical bias can leave relative differences unchanged.",
            "Two checkpoints plus one fitting target are still only two checks. This does not score or approve a survey.",
        },
        pt = {
            "RMSE e checagem independente",
            "Compare posições estimadas com referências independentes de checagem. Os pontos usados no ajuste não substituem checkpoints.",
            "RMSE absoluto em metros: raiz da média dos quadrados das distâncias 3D. O jogo exige pelo menos três correspondências e distribuição pela área.",
            "Sem correspondências suficientes o resultado é insuficiente, nunca zero. Sigma do filtro e resíduo entre passadas não são o mesmo RMSE absoluto.",
            "Exemplo didático: erros 3D independentes de 0,30, 0,40 e 0,20 m resultam em RMSE de 0,311 m. Um viés vertical comum pode preservar as diferenças relativas.",
            "Dois checkpoints e um alvo de ajuste ainda são só duas checagens. Isso não avalia nem aprova um levantamento.",
        },
    },
    -- Original boresight reference; no calibration or survey state.
    ["boresight"] = {
        en = {
            "Boresight: mounting orientation",
            "In the workshop passes, fit the relative sensor-to-body orientation using shared surfaces.",
            "Radians; at 100 m, a 0.001 rad angular error causes approximately 0.10 m of lateral displacement.",
            "The workshop requires at least three nonparallel planes to observe the full adjustment. A low residual on one plane does not guarantee full calibration.",
            "A floor and two perpendicular walls span three directions. Three angled vertical walls lack a vertical normal component.",
            "This is only a plane-coverage example. It does not fit or validate a mounting orientation.",
        },
        pt = {
            "Boresight: orientação de montagem",
            "Nas passadas da oficina, ajuste a orientação relativa entre sensor e veículo usando superfícies comuns.",
            "Radianos; a 100 m, um erro angular de 0,001 rad causa aproximadamente 0,10 m de desvio lateral.",
            "A oficina exige pelo menos três planos não paralelos para observar o ajuste completo. Resíduo baixo em um único plano não garante calibração completa.",
            "Um piso e duas paredes perpendiculares cobrem três direções. Três paredes verticais inclinadas em planta não têm componente vertical na normal.",
            "O exemplo só trata da cobertura de direções. Não ajusta nem valida a orientação de montagem.",
        },
    },
    -- Read-only original mount reference; no calibration or survey state.
    ["lever-arm"] = {
        en = {
            "Lever arm",
            "The sensor is offset from the vehicle origin. A 0.10 m error in the estimated lever arm produces a 0.10 m error without rotation.",
            "Metres in the body frame; attitude rotates this vector before adding it to the trajectory position.",
            "Physical and estimated mounts are separate. Knowing the slot does not reveal the correct mount to processing.",
            "Teaching example: 0.10 m East initially becomes 0.10 m North after a +90 degree turn. The magnitude is unchanged. This does not calibrate the sensor.",
        },
        pt = {
            "Braço de alavanca (lever arm)",
            "A posição do sensor é deslocada em relação à origem do veículo. Um erro de 0,10 m no braço estimado produz 0,10 m de erro sem rotação.",
            "Metros no referencial do veículo; a atitude gira esse vetor antes de somá-lo à posição da trajetória.",
            "Montagem física e estimada são distintas. Conhecer o slot não revela a montagem correta ao processamento.",
            "Exemplo: 0,10 m a Leste passa a 0,10 m ao Norte após um giro de +90 graus. O módulo permanece igual. Isso não calibra o sensor.",
        },
    },
    -- The original bench article is read-only, not a calibration service.
    ["camera-bench"] = {
        en = {
            "Camera calibration",
            "On the bench, observe a known grid in at least three distinct poses and reserve another pose for validation.",
            "Intrinsics fx, fy, cx and cy are in pixels; k1 and k2 describe normalized radial distortion. The solver minimizes reprojection residuals.",
            "Pinhole model with two radial terms. A low residual on the fitted grid does not replace independent validation or mounting calibration.",
            "A held-out residual of 1.20 px on each axis is 1.697 px in 2D: above the original 1.50 px limit. This example does not calibrate the camera.",
        },
        pt = {
            "Calibração de câmera",
            "Na bancada, observe uma grade conhecida em pelo menos três poses distintas e reserve outra pose para validação.",
            "Intrínsecos fx, fy, cx e cy em pixels; k1 e k2 descrevem distorção radial normalizada. O solver minimiza resíduos de reprojeção.",
            "Modelo pinhole com dois termos radiais. Um resíduo baixo na grade usada no ajuste não substitui validação independente nem calibração de montagem.",
            "Na pose reservada, 1,20 px em cada eixo dá 1,697 px em 2D: acima de 1,50 px. Este exemplo não calibra a câmera.",
        },
    },
    -- Original Geopédia reading only; no acquisition, review or account access.
    ["lidar-occlusion"] = {
        en = {
            "LiDAR: occlusion and passes",
            "A facade or vehicle can hide the required surface. Another pass with a different line of sight can fill the gap.",
            "Coverage is observed useful area divided by required area. High density in one part does not compensate for an unobserved area.",
            "The preview does not certify completeness. Octrees, chunks and LOD representatives speed queries and drawing; QC still uses original samples.",
            "Reading this does not record a pass, change observations, or approve a survey.",
        },
        pt = {
            "LiDAR: oclusão e passadas",
            "Uma fachada ou veículo pode ocultar a superfície exigida. Outra passada com linha de visada diferente pode preencher a lacuna.",
            "Cobertura é área útil observada dividida pela área exigida. Alta densidade em uma parte não compensa uma área sem observações.",
            "A prévia não certifica completude. Octree, chunks e representantes de LOD aceleram consulta e desenho; o CQ continua usando amostras originais.",
            "Ler isso não registra uma passada, altera observações nem aprova um levantamento.",
        },
    },
    -- Archived street signs only: no interactive phone and no player state reads.
    ["dispatch-phone"] = {
        en = {
            "Original dispatch payphone archive",
            "Original dispatcher: DISPATCH PAYPHONE · SÃO DATUM",
            "Original street sign: Dispatch Payphone [E]",
            "Original prompt: [E] Answer Dispatch Payphone (Accept Street Contract)",
            "Original unavailable message: No compatible dispatch offers right now. Upgrade your platform or check Tablet [Tab].",
            "These are original labels, not MTA controls or live offers. Answering was separate from the story marker.",
        },
        pt = {
            "Arquivo original do orelhão de despacho",
            "Título original do despacho: ORELHÃO DE DESPACHO · SÃO DATUM",
            "Placa original da rua: Orelhão de Despacho [E]",
            "Comando original: [E] Atender Orelhão de Despacho (Aceitar Contrato)",
            "Mensagem original sem oferta: Sem chamadas compatíveis agora. Evolua a plataforma ou abra o Tablet [Tab].",
            "São textos originais, não comandos nem ofertas do MTA. O orelhão era separado do marcador da história.",
        },
    },
    -- Original reference only: no estimator, recorded trajectory, or account access.
    drift = {
        en = {
            "Trajectory drift and uncertainty",
            "During GNSS outages the filter propagates position, velocity and covariance. New observations can constrain uncertainty growth.",
            "Position sigma in metres; 3D sigma is the square root of the sum of the three component variances. GNSS solution age is in seconds.",
            "σ is model uncertainty, not error measured against truth.",
            "City diagnostics use observations and retain a bounded trail; this trajectory does not replace product georeferencing.",
            "This reading does not change a GNSS fix, approve a survey, or replace product georeferencing.",
        },
        pt = {
            "Deriva e incerteza de trajetória",
            "Durante interrupções GNSS, o filtro propaga posição, velocidade e covariância. Novas observações podem restringir o crescimento da incerteza.",
            "Sigma de posição em metros; sigma 3D é a raiz da soma das variâncias das três componentes. Idade da solução GNSS em segundos.",
            "σ é incerteza do modelo, não erro medido contra a verdade.",
            "O diagnóstico da cidade usa observações e mantém um trajeto limitado; sua trajetória não substitui o georreferenciamento do produto.",
            "A leitura não altera uma solução GNSS, aprova o levantamento ou substitui o georreferenciamento do produto.",
        },
    },
    -- Prepared rack revision witness only; never read actual calibration or campaign state.
    ["rack-history"] = {
        en = {"Camera mount history",
            "Teaching example: at 10 s, slot A has a +0.25 m physical and estimated lever arm along body X, not map East.",
            "The 12 s capture keeps slot A’s original revision. Slot B has no mount at 24.999 s in this example.",
            "From 25 s, slot B is physically −0.35 m but still estimated at +0.25 m. The estimate is stale; inspect the mount.",
            "At 26 s, the 0.60 m mount discrepancy is not survey RMSE. Reading does not calibrate anything."},
        pt = {"Histórico da montagem da câmera",
            "Exemplo didático: aos 10 s, a posição física e estimada no suporte A é +0,25 m no eixo X do veículo, não no Leste do mapa.",
            "A captura aos 12 s mantém a revisão do suporte A. Neste exemplo, o suporte B ainda não tem montagem aos 24,999 s.",
            "A partir de 25 s, no suporte B a posição física é −0,35 m, mas a estimativa segue em +0,25 m. Inspecione a montagem.",
            "Aos 26 s, a diferença de 0,60 m na montagem não é o RMSE do levantamento. Este verbete não calibra sensores."},
    },
    ['field-dispatch'] = {
        en = {'Original field activity dispatch',
            'Radio Dispatch: Clock running: keep a steady capture pace without sacrificing frame overlap.',
            'Dona Clara: Hold position for five seconds over the brass cap to log the landmark in Geopedia.',
            'The five seconds are for a landmark, not the RTK fix timer. Reading starts neither.'},
        pt = {'Orientações originais das atividades de campo',
            'Rádio Despacho: Cronômetro ativo: mantenha velocidade segura de captura sem perder sobreposição.',
            'Dona Clara: Permaneça imóvel por cinco segundos sobre o pino para registrar o marco na Geopédia.',
            'Os cinco segundos são para o marco, não para a fixação RTK. A leitura não inicia nenhuma das duas atividades.'},
    },
    ['workshop-voices'] = {
        en = {'Engineer Arnaldo | Original workshop dialogue',
            'Arcade Mode: the exact same damped least-squares solver is tuning your batch.',
            'Technical Mode: inspect three-axis residuals and apply the recommended solver step.',
            'Read-only archive. No fit, calibration or payment is made here.'},
        pt = {'Engenheiro Arnaldo | Diálogo original na oficina',
            'Modo Arcade: o mesmo solver de mínimos quadrados está ajustando o lote por você.',
            'Modo Técnico: observe os resíduos nos três eixos e aplique o passo sugerido.',
            'Arquivo de leitura. Não ajusta, calibra nem cobra nada.'},
    },
    ['test-track'] = {
        en = {'Engineer Arnaldo | Original test-track dialogue',
            'Test track: perform a reversed return pass to resolve the lever-arm offset.',
            'Read-only archive. A return pass alone does not prove the calibration is observable or start a route.'},
        pt = {'Engenheiro Arnaldo | Diálogo original na pista de testes',
            'Pista de testes: faça a passada de retorno invertida para fechar o vetor de braço.',
            'Arquivo de leitura. Uma passada de retorno não prova a observabilidade da calibração nem inicia uma rota.'},
    },
    ['port-foreman'] = {
        en = {'Mestre Bastos | Original dock dialogue',
            'If the Cement Cartel blocks the yard, switch to Calm City or return once heat cools off.',
            'Read-only archive. This does not start an encounter or change your mode.'},
        pt = {'Mestre Bastos | Diálogo original no cais',
            'Se o pessoal do Cimento fechar o pátio, acione a rota calma ou volte depois do alerta.',
            'Arquivo de leitura. Não inicia um encontro nem muda o modo.'},
    },
    ['recovery'] = {
        en = {'Original MMS | Safe vehicle recovery',
            'Original vehicle loss: buffered or unfinished offload entries without a committed manifest are lost. Committed protected batches stay safe; an old loss is not counted again.',
            'The contract incident checks expiry first. At exact expiry, an active contract discards pending field batches but retains its state. Strictly after expiry it becomes expired.',
            'An inactive or already expired contract rejects the incident; no contract means no incident result. None prevents the original safe mobility recovery.',
            'Original safe Office ENU position is supplied; previously mounted mode returns, heading and speed are zero, damage is cleared. This is not a new vehicle purchase.',
            'The original locomotion counter refills to its mounted profile, virtual storage clears and GimbalinaFled resets. This does not decide the separate automotive counter.',
            'Read-only reference. Native GTA player death is a different event; this page does not teleport, reset a live vehicle, change custody, approve a survey or pay Coords.'},
        pt = {'MMS original | Recuperação segura do veículo',
            'Perda do veículo: lotes em campo ou em transferência sem manifesto confirmado são perdidos. Lotes protegidos permanecem; perdas antigas não contam novamente.',
            'O contrato avalia a expiração primeiro. No instante exato, um contrato ativo descarta lotes de campo e mantém o estado. Após esse instante, expira.',
            'Contrato inativo ou já expirado rejeita o incidente; sem contrato, não há resultado. Nada disso impede a recuperação original da mobilidade.',
            'Posição ENU segura da Oficina é fornecida; retorna o modo montado anterior, rumo e velocidade zerados, dano removido. Não é compra de outro veículo.',
            'A autonomia original de locomoção volta ao perfil montado, armazenamento zera e GimbalinaFled reinicia. Não decide o contador automotivo separado.',
            'Arquivo de leitura. Morte nativa no GTA é outro evento; não teleporta, restaura veículo, altera custódia, aprova levantamento ou paga Coords.'},
    },
    ['impact'] = {
        en = {'Original MMS | Automotive rack impact',
            'Closing speed is not the player vehicle change in speed. A fresh automotive contact at 0.75 m/s or more uses delta-v = 0.65 x closing speed.',
            'Original threshold: 3.0 x (1 + 0.10 x Defensive Driving rank), rank clamped 0-3. At or above it, the physical rack becomes misaligned.',
            'Below threshold: damage = 1.5 x delta-v. At or above: 12.5 x (delta-v - threshold + 1). Round to two decimals; accumulated damage is capped at 100.',
            'Example: closing speed 4.8 m/s gives delta-v 3.12 m/s. Rank 0: 14.00 damage; rank 1: 4.68 damage and no new misalignment.',
            'A first qualifying impact sets yaw to 0.01 rad only if zero. Existing nonzero yaw is retained; later small hits do not repair it.',
            'Native GTA health loss is not this measured delta-v. Read-only original reference; no native damage, custody, calibration or survey changes.'},
        pt = {'MMS original | Impacto no suporte automotivo',
            'Velocidade de aproximação não é a variação de velocidade do carro. Novo contato automotivo a partir de 0,75 m/s usa delta-v = 0,65 x aproximação.',
            'Limiar original: 3,0 x (1 + 0,10 x nível de Direção Defensiva), nível limitado de 0 a 3. No limiar ou acima, há desalinhamento físico.',
            'Abaixo do limiar: dano = 1,5 x delta-v. No limiar ou acima: 12,5 x (delta-v - limiar + 1). Duas casas decimais; dano acumulado limitado a 100.',
            'Exemplo: aproximação de 4,8 m/s dá delta-v de 3,12 m/s. Nível 0: dano 14,00; nível 1: dano 4,68 e sem novo desalinhamento.',
            'Primeiro impacto qualificado fixa guinada de 0,01 rad apenas se zero. Mantém guinada não nula; impacto pequeno posterior não repara.',
            'Perda de vida nativa do GTA não é delta-v medido. Arquivo de leitura; não altera dano, custódia, calibração ou levantamento.'},
    },
    ['traffic'] = {
        en = {'Original São Datum | Erratic traffic',
            'Unsteady driver nearby. Slow down and give them room.',
            'The checkpoint stopped an erratic driver.',
            'Original spawn rolls: 2% by day, 8% at night, 12% on weekends within 85 m of the Music Bar. Calm protection suppresses them.',
            'A new agent is classified once; motion follows the 2.5 physical-second warning. Calm cancels the state and does not reactivate that same driver.',
            'Checkpoint: an erratic agent crossing the 10.5 m radius is removed. No new car appears within 80 m of the player.',
            'Read-only original story reference; no native traffic, survey data, reward or progress change.'},
        pt = {'São Datum original | Trânsito errático',
            'Motorista dirigindo de forma errática. Reduza a velocidade e mantenha distância.',
            'A blitz retirou um motorista errático de circulação.',
            'Chance original: 2% de dia, 8% à noite, 12% nos fins de semana até 85 m do Bar Musical. A proteção tranquila suprime a ocorrência.',
            'O agente é classificado uma vez; a oscilação começa após aviso de 2,5 segundos físicos. A proteção cancela o estado sem reativá-lo.',
            'Blitz: o agente errático que cruza o raio de 10,5 m é retirado. Um novo carro não aparece a menos de 80 m do jogador.',
            'Arquivo narrativo de leitura; não muda trânsito nativo, dados, recompensa ou progresso.'},
    },
    factions = {
        en = {'Fictional factions of São Datum',
            'Crooked Benchmark Syndicate: moves survey marks to dispute parcel boundaries.',
            'Cement Cartel: tries to keep clandestine construction out of official surveys.',
            'Old Map Mob: defends the paper parcel maps from 1974.',
            'Flat Earth Society: interferes with navigation observations and survey imagery.',
            'EasyMap Inc.: a rival contractor competing for mapping work.',
            'The neighborhood association is the legitimate contact for contract-specific survey permission, not a faction.'},
        pt = {'Facções fictícias de São Datum',
            'Sindicato do Marco Torto: desloca marcos para contestar divisas cadastrais.',
            'Cartel do Cimento: tenta manter obras clandestinas fora dos levantamentos oficiais.',
            'Máfia do Mapa Velho: defende as plantas cadastrais em papel de 1974.',
            'Sociedade da Terra Plana: interfere nas observações de navegação e nas imagens do levantamento.',
            'MapaFácil S/A: empresa concorrente que disputa os serviços de mapeamento.',
            'A associação do bairro é o contato legítimo para autorizar a coleta do contrato; não é uma facção.'},
    },
    radio = {
        en = {'Geodesy FM | Professor Helena',
            'Reflections between glass-fronted buildings can distort GNSS readings. Check suspicious jumps before relying on the position.',
            'The antenna and camera are in different places. As the vehicle turns, account for that calibrated separation.',
            'A confirmed stop can give the filter a zero-velocity observation. A traffic signal alone does not prove the vehicle stopped.'},
        pt = {'Geodésia FM | Professora Helena',
            'Reflexos entre prédios envidraçados podem alterar leituras GNSS. Confira saltos suspeitos antes de confiar na posição.',
            'A antena e a câmera ficam em lugares diferentes. Ao virar com o veículo, considere essa separação calibrada.',
            'Uma parada confirmada pode fornecer ao filtro uma observação de velocidade zero. O semáforo sozinho não comprova a parada.'},
    },
    -- Exact original recording text; keep the existing radio summary and its guardrails.
    ["radio-original"] = {
        en = {"Geodesy FM | Professor Helena",
            "Geodesy FM: inside reflective urban canyons, watch out for multipath ambiguity jumps.",
            "Geodesy FM: every centimeter between antenna and camera turns into curve drift without lever-arm calibration.",
            "Geodesy FM: pausing at red lights is not wasted time — it gives your filter clean zero-velocity updates.",
            "Archive only. A red light alone does not prove a stop; the lever-arm line is not an error formula."},
        pt = {"Geodésia FM | Professora Helena",
            "Geodésia FM: entre prédios espelhados, desconfie de saltos de ambiguidade por multipercurso.",
            "Geodésia FM: todo centímetro entre antena e câmera vira erro na curva sem braço calibrado.",
            "Geodésia FM: parar no semáforo não é tempo perdido — é observação de velocidade zero para o filtro.",
            "Apenas arquivo. O sinal vermelho não comprova uma parada; a fala sobre braço de alavanca não é uma fórmula de erro."},
    },
    -- Original localized station lines, not the authored campaign broadcasts.
    ["radio-geodesy-short"] = {
        en = {
            "Geodesy FM",
            "Geodesy FM: 'Keep your baseline wide and your chicken calm!'",
            "Geodesy FM: 'Orthometric height H = h - N, never confuse your datum!'",
            "Geodesy FM: 'Traffic flowing smoothly on Commerce Avenue!'",
            "Localized subtitles only. This is not Professor Helena's campaign broadcast.",
        },
        pt = {
            "Geodésia FM",
            "Geodésia FM: 'Mantenha a base de paralaxe larga e a galinha calma!'",
            "Geodésia FM: 'Altura ortométrica H = h - N, nunca confunda seu datum!'",
            "Geodésia FM: 'Trânsito fluindo bem na Avenida do Comércio!'",
            "Somente legendas localizadas. Não é a transmissão de campanha da Professora Helena.",
        },
    },
    ["radio-multipath"] = {
        en = {
            "Multipath Radio",
            "Caller on Multipath Radio: 'My GPS put me inside the bay—must be the flat Earth!'",
            "Host: 'No sir, that's urban canyon multipath bouncing off glass towers.'",
            "Multipath Radio: 'Keep your RTK base within 2 km and your lens spotless!'",
            "Fictional exchange: the host corrects the caller. The 2 km line is not a different RTK rule.",
        },
        pt = {
            "Rádio Multicaminho",
            "Ouvinte na Rádio Multicaminho: 'Meu GPS me jogou no mar — só pode ser Terra Plana!'",
            "Locutor: 'Calma, amigo, isso é multicaminho nos prédios de vidro da Orla.'",
            "Rádio Multicaminho: 'Mantenha a base RTK a menos de 2 km e a lente limpa!'",
            "Diálogo fictício: o locutor corrige o ouvinte. A fala dos 2 km não altera a regra RTK.",
        },
    },
    ["radio-carrier"] = {
        en = {
            "Carrier Wave",
            "Carrier Wave: 'Night shift crews, watch out for erratic drivers near the bars.'",
            "Carrier Wave: 'Double-check your boresight calibration after hitting potholes.'",
            "Carrier Wave: 'São Datum Municipal Master Plan needs clean point clouds!'",
            "Original localized subtitles. Reading them does not recalibrate the camera or start a survey.",
        },
        pt = {
            "Onda Portadora",
            "Onda Portadora: 'Turno da noite, atenção aos motoristas erráticos perto dos bares.'",
            "Onda Portadora: 'Confira a calibração de boresight após passar em buracos.'",
            "Onda Portadora: 'O novo Plano Diretor de São Datum precisa de nuvens limpas!'",
            "Legendas originais localizadas. Ler não recalibra a câmera nem inicia um levantamento.",
        },
    },
    -- Read-only transcript, shared gsa-spec d27e09708bda5f2af702ddaa523ad6a558cb6f38.
    -- Keep it separate from Professor Helena’s technical show.
    news = {
        en = {"São Datum News | Anchor Lucas",
            "Municipal decree protects calm survey corridors",
            "Eligible Calm Routes keep the same contract pay and quality requirements.",
            "Questions over bronze survey marks near the Port wharves",
            "The condition and whereabouts of the marks are under investigation. The bulletin does not identify a cause.",
            "Open Municipal Cadastre milestone",
            "The station reports fewer disputes over downtown sidewalks and drainage after the municipal cadastre update."},
        pt = {"Notícias São Datum | Locutor Lucas",
            "Decreto municipal protege corredores de levantamento da Rota Calma",
            "As Rotas Calmas elegíveis mantêm o pagamento e as exigências de qualidade do contrato.",
            "Marcos de bronze perto das docas do Porto são alvo de apuração",
            "O estado e a localização dos marcos estão sendo investigados. O boletim não identifica uma causa.",
            "Avanço no Cadastro Municipal Aberto",
            "A rádio noticia menos disputas sobre calçadas e drenagem no centro após a atualização do cadastro municipal."},
    },
    -- Bilingual archival Geopédia entry; no occupation or equipment unlock.
    waterfront = {
        en = {"Tropica Waterfront FM | DJ Sol",
            "Tropica Waterfront FM: clear skies and steady light along the bay — prime conditions for facade capture.",
            "Tropica Waterfront FM: coastal shower arrives at 4 PM; adjust shutter exposure before raindrops hit.",
            "Tropica Waterfront FM: acoustic sunset session as field crews wrap up twilight collections.",
            "Original radio transcript. This is not live weather, audio, or a survey instruction."},
        pt = {"Orla Trópica FM | DJ Sol",
            "Orla Trópica FM: céu aberto e brisa leve na Orla — luz difusa ideal para fotogrametria de fachadas.",
            "Orla Trópica FM: frente úmida prevista às 16h; ajuste a exposição antes da chuva chegar.",
            "Orla Trópica FM: som acústico enquanto as equipes recolhem os últimos dados do crepúsculo.",
            "Transcrição original de rádio. Não é previsão ao vivo, áudio nem instrução de levantamento."},
    },
    marks = {
        en = {"Survey marks and historical geodesy",
            "Zero Stone and Clock Tower connect the São Datum network to position and height references. Verify a displaced mark before using it as control.",
            "Coordinates and heights in metres need a declared reference. The game separates a mark’s catalogued coordinate from its physical position.",
            "São Datum and its history are fictional; the local system has no EPSG code. The network is not a historical reconstruction of a real survey.",
            "Reading this entry does not count as a visit or certify the mark as control."},
        pt = {"Marcos e geodésia histórica",
            "O Marco Zero e a Torre do Relógio conectam a rede de São Datum às referências de posição e altura. Verifique um marco deslocado antes de usá-lo como controle.",
            "Coordenadas e alturas em metros só têm significado com referência declarada. O jogo distingue coordenada catalogada e posição física do marco.",
            "São Datum e sua história são fictícios; o sistema local não possui código EPSG. A rede não é uma reconstrução histórica de um levantamento real.",
            "Ler este verbete não registra uma visita nem certifica o marco como ponto de controle."},
    },
    sepia = {
        en = {'Daguerreotype Sepia Filter',
            'In the original São Datum tablet, Sepia starts off and is independent of retro dithering.',
            'Sepia changes the screen only, not saved photos, quality checks, privacy masks or exports.',
            'Turn both switches off to restore the unfiltered screen. No medal, contract or purchase is required.',
            'Reference only. Does not change this client’s display or unlock City Point View.'},
        pt = {'Filtro Sépia Daguerreótipo',
            'No tablet original de São Datum, o filtro começa desligado e é independente do pontilhado retrô.',
            'O sépia muda só a tela, não as fotos salvas, o CQ, as máscaras de privacidade ou as exportações.',
            'Desligue os dois filtros para restaurar a tela sem efeito. Não exige medalha, contrato nem compra.',
            'Apenas referência. Não muda a tela deste cliente nem libera a cidade em nuvem de pontos.'},
    },
    parkphoto = {
        en = {'Central park calm photo survey',
            'An insurer commissions this optional photography job in Old Center. It is not Gimbalina’s sprint or a parking offer.',
            'The calm inner and perimeter routes use different groups of benches. Keep the assigned bench list.',
            'Example: 01, 02 and 04 are assigned. Benches 01, 02 and 03 still fail at 99% area coverage.',
            'Office checks every assigned bench, at least 85% area and 80% valid photos, redaction and a valid bundle.',
            'Reference only. Does not start a job, change Coords or award a sprint medal.'},
        pt = {'Levantamento tranquilo no parque central',
            'Uma seguradora encomenda este levantamento fotográfico opcional no Centro Antigo. Não é o desafio da Gimbalina nem uma oferta de estacionamento.',
            'As rotas tranquilas interna e perimetral usam grupos diferentes de bancos. Preserve a lista de bancos designados.',
            'Exemplo: os bancos 01, 02 e 04 foram designados. Os bancos 01, 02 e 03 não bastam com 99% de cobertura.',
            'O escritório verifica cada banco designado, ao menos 85% de cobertura e 80% de fotos válidas, anonimização e formato válido.',
            'Apenas consulta. Não inicia um contrato, altera Coords nem concede medalha.'},
    },
    parksprint = {
        en = {'Gimbalina’s Park Sprint',
            'Elias and Gimbalina take on a 200 m Central Park slalom, with three gates between start and finish.',
            'On a bicycle or handcart, the clock starts at the line, not during the approach.',
            'Both head angles must stay within ±5°: 95 steady samples of 100 qualify; 94 do not.',
            'The original bicycle earns gold through 20 s or silver through 24 s. A steady valid run otherwise earns bronze.',
            'The original quick run tracks best times but pays no Coords. This is a reference, not a playable sprint or survey contract.'},
        pt = {'Desafio da Gimbalina',
            'Elias e Gimbalina encaram 200 m de slalom no Parque Central, com três portões entre a largada e a chegada.',
            'De bicicleta ou carrinho de mão, o cronômetro começa na linha, e não durante a aproximação.',
            'Os dois ângulos da cabeça devem ficar dentro de ±5°: 95 amostras estáveis de 100 passam; 94 não.',
            'Na bicicleta original, o ouro vale até 20 s e a prata até 24 s. Uma prova válida e estável acima desse tempo rende bronze.',
            'A prova rápida original registra recordes, mas não paga Coords. Este verbete não inicia uma prova nem um contrato.'},
    },
    -- Original privacy-reference text and a synthetic derivative. It never opens files or applies real masks.
    -- Original technical reference; not a camera-control or mission command.
    exposure = {
        en = {
            "Exposure, Motion Blur, Glare & Rolling Shutter",
            "Dim dusk streets lengthen exposure, smearing signs when moving fast or facing low sunlight.",
            "Pixel displacement and clipping flags driven by physical camera exposure, readout time, and speed.",
            "Single-frame integrated smear and glare model rather than full photon-by-photon sensor raytracing.",
            "At 12 m and 1/125 s, the shared facade example gives 3.20 px at 30 m/s and 0.32 px at 3 m/s. The fixture's blur limit is 2 px.",
            "Exposure time measures integration; readout staggers rows. This example is translation only. Passing blur alone does not approve a survey.",
        },
        pt = {
            "Exposição, Arrasto, Ofuscamento e Rolling Shutter",
            "Ruas noturnas exigem maior tempo de exposição, ampliando arrasto em movimento rápido ou contra o sol.",
            "Deslocamento em pixels e saturação calculados pela exposição, tempo de leitura e velocidade.",
            "Modelo integrado por quadro sem traçado espectral fóton a fóton.",
            "A 12 m e 1/125 s, o exemplo de fachada dá 3,20 px a 30 m/s e 0,32 px a 3 m/s. O limite de arrasto do exemplo é 2 px.",
            "Exposição é tempo de integração; a leitura separa as linhas no tempo. Só translação no exemplo. Passar só no arrasto não aprova o levantamento.",
        },
    },
    privacy = {
        en = {
            "Mandatory Privacy Redaction",
            "Pedestrian faces and storefront tags block delivery approval until explicitly masked in office processing.",
            "Binary delivery predicate (privacy_redacted); applies RGB(32,32,32) pixel redaction to derived artifacts only.",
            "Derived thumbnails/products are masked without mutating raw SHA-256 survey archives.",
            "Synthetic 3×2 thumbnail: the two authorized pixels (1,0) and (1,1), counted from zero, become RGB(32,32,32).",
            "The other four pixels and the raw image stay unchanged. This lesson never edits an image or approves a delivery.",
        },
        pt = {
            "Mascaramento Obrigatório de Privacidade",
            "Rostos de pedestres e vitrines bloqueiam a entrega até aplicação explícita das máscaras no escritório.",
            "Predicado binário obrigatório (privacy_redacted); aplica bloqueio RGB(32,32,32) em artefatos derivados.",
            "Derivados mascarados preservam integralmente os arquivos brutos e seu SHA-256.",
            "Miniatura fictícia 3×2: os dois pixels autorizados (1,0) e (1,1), contados a partir de zero, viram RGB(32,32,32).",
            "Os outros quatro pixels e a imagem bruta não mudam. Este verbete não edita imagens nem aprova entregas.",
        },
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

-- Compare prepared one-dimensional intervals on the same two-metre-wide
-- strip. This is the illustrative Geopédia case, not a live camera model.
local function example_overlap(speed)
    local first_length, second_length, width, hz = 10, 10, 2, 2
    local travel = speed / hz
    local intersect = math.max(0, math.min(first_length, travel + second_length) - math.max(0, travel))
    return 100 * intersect * width / math.max(first_length * width, second_length * width)
end

local function tell(player, line)
    outputChatBox('[GSA Geopédia] ' .. line, player)
end

-- Same invented drain example as the OTA two-view lesson. The camera
-- kernel checks its shared smaller-angle and forward-ray rules.
local function show_parallax(player, lines)
    local west = {origin = {-1.5,-5,1.4}, direction = {1.5,5,-1.4}}
    local repeat_west = {origin = {-1.5,-5,1.4}, direction = {1.5,5,-1.4}}
    local east = {origin = {1.5,-5,1.4}, direction = {-1.5,5,-1.4}}
    local duplicate = Camera.triangulate(west, repeat_west)
    local solved = Camera.triangulate(west, east)
    tell(player, lines[2])
    tell(player, lines[3]:format(duplicate and 1 or 0))
    tell(player, lines[4]:format(solved and 1 or 0))
    tell(player, lines[5])
end

-- Prepared source cases: gsa-spec 08d20057, fixtures/hist-03-relative-pairs/cases.json.
-- Unlike the MTA mission's local station pairs, these have different width
-- and height endpoints, as in the original independent-check fixture.
local function sidewalk_measures(points)
    local across = S.sub(points.back, points.curb)
    return math.sqrt(across[1]^2 + across[2]^2), points.curb[3] - points.foot[3]
end

local function show_relative(player, lines, portuguese)
    local reference = {curb = {0,0,.15}, back = {1.5,2,.25}, foot = {0,0,0}}
    local shifted = {curb = {.5,-.4,.45}, back = {2,1.6,.55}, foot = {.5,-.4,.3}}
    local reversed = {curb = {0,0,-.15}, back = {1.5,2,.25}, foot = {0,0,0}}
    local w0, h0 = sidewalk_measures(reference)
    local function errors(points)
        local width, height = sidewalk_measures(points)
        return width, height, math.sqrt(((width-w0)^2 + (height-h0)^2)/2)
    end
    local function decimal(format, value)
        local label = format:format(value):gsub('%.',',')
        return label
    end
    local w1,h1,r1 = errors(shifted)
    local w2,h2,r2 = errors(reversed)
    tell(player, lines[2])
    if portuguese then
        tell(player, lines[3]:format(decimal('%.2f',w1),decimal('%+.2f',h1),decimal('%.3f',r1)))
        tell(player, lines[4]:format(decimal('%.2f',w2),decimal('%+.2f',h2),decimal('%.3f',r2),decimal('%.2f',.20)))
    else
        tell(player, lines[3]:format(w1,h1,r1))
        tell(player, lines[4]:format(w2,h2,r2,.20))
    end
    tell(player, lines[5])
end

addCommandHandler('gsageopedia', function(player, _, topic, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local key = topic and topic:lower()
    local selected = locale and language[locale:lower()] or nil
    if extra or not text[key] or (locale and not selected) then
        tell(player, 'Topics: frame|heights|checks|coverage|overlap|relative|parallax|timing|factions|radio|news|parksprint|marks|waterfront|rmse|frame-height-note|coverage-note|checks-note|territory-meter')
        tell(player, 'Original references: traffic|timing-note|mentors|radio-original|dmi-zupt|drift|navigation-map|dispatch-phone|lidar-occlusion|lidar-returns|lidar-preview|gnss-base|dgnss-sky [en|pt]')
        tell(player, 'Mount and navigation references: recovery|impact|rack-history|camera-bench|lever-arm|imu-ins|boresight|privacy|exposure|overlap-note|navigation-start [en|pt]')
        tell(player, 'Original localized station subtitles: radio-geodesy-short|radio-multipath|radio-carrier [en|pt]; park photo survey: parkphoto [en|pt]; display: sepia [en|pt]')
        tell(player, 'Original dialogue: field-dispatch|workshop-voices|test-track|port-foreman [en|pt]')
        tell(player, 'Original faction palettes: /gsafactionidentity [id] [en|pt]')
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
    elseif key == 'overlap' then
        tell(player, lines[2])
        tell(player, lines[3]:format(example_overlap(6), example_overlap(8), example_overlap(10)))
        tell(player, lines[4])
    elseif key == 'parallax' then
        show_parallax(player, lines)
    elseif key == 'relative' then
        show_relative(player, lines, selected == 'pt')
    elseif key == 'coverage' or key == 'timing' or key == 'factions' or key == 'traffic' or key == 'impact' or key == 'recovery' or key == 'radio' or key == 'news' or key == 'parksprint' or key == 'parkphoto' or key == 'sepia' or key == 'marks' or key == 'waterfront'
            or key == 'timing-note' or key == 'mentors' or key == 'radio-original' or key == 'rack-history' or key == 'dmi-zupt' or key == 'drift' or key == 'navigation-map' or key == 'navigation-start' or key == 'dispatch-phone'
            or key == 'lidar-occlusion' or key == 'lidar-preview' or key == 'camera-bench' or key == 'lidar-returns' or key == 'gnss-base' or key == 'lever-arm' or key == 'imu-ins' or key == 'boresight' or key == 'rmse' or key == 'privacy' or key == 'exposure' or key == 'frame-height-note' or key == 'overlap-note' or key == 'coverage-note' or key == 'checks-note' or key == 'territory-meter' or key == 'dgnss-sky'
            or key == 'radio-geodesy-short' or key == 'radio-multipath' or key == 'radio-carrier' or key == 'workshop-voices' or key == 'field-dispatch' then
        for index = 2, #lines do tell(player, lines[index]) end
    else
        tell(player, lines[2])
        tell(player, lines[3])
    end
end)
