# Estado da implementação

O Tida integra acesso local à galeria, revisão de duplicatas, classificação por metadados e OCR local, SHA-256, pHash, dHash e estimativa de nitidez. O painel consulta a capacidade de armazenamento e a análise pode ser pausada e retomada com reaproveitamento dos resultados por arquivo. A galeria permite agrupar, ordenar, proteger e reclassificar imagens.

## Cobertura

O teste de escala usa 50 mil registros sintéticos para verificar agrupamento e cálculo de economia. A medição de tempo, memória e bateria com 50 mil arquivos reais continua pendente. A classificação de memes usa regras sobre texto e posição da legenda.

Os cenários de acesso limitado, mudança externa durante a revisão, confirmação do sistema e restauração da lixeira ainda exigem validação ponta a ponta. O build iOS e a verificação de arquivos disponíveis apenas no iCloud dependem de um ambiente Apple.

Validação em 05/12/2026. flutter analyze sem problemas, 11 testes unitários e de widgets aprovados, teste de revisão demonstrativa e teste de OCR e armazenamento aprovados no emulador Android. APK debug compilado. A revisão inicial de integração foi repetida após conflito entre compilações simultâneas.

Desempenho: worker reutilizado para SHA-256 e métricas, cache de imagens limitado a 32 MiB, pausa ao sair de primeiro plano e cache dos grupos entre reconstruções. flutter analyze sem problemas e 11 testes aprovados. Pendente: tabelas relacionais, consultas paginadas, seleção por consulta, agrupamento incremental e testes em bibliotecas reais.

Catálogo SQLite versão 2: migração dos itens existentes, índices por categoria, data, tamanho, confiança e hash, e API de consulta paginada. Os widgets e o scanner ainda carregam o catálogo completo e os agrupamentos continuam em memória. Pendente integrar paginação, agregados no banco, seleção por consulta e processamento incremental. Validação: flutter analyze sem problemas e 12 testes aprovados.

O scanner agora grava os resultados parciais e o progresso em uma transação por página de até 64 itens, preservando o catálogo publicado durante análises incompletas. Flutter analyze sem problemas e 13 testes aprovados. A interface ainda carrega todos os itens e permanece pendente a integração de paginação, seleção por consulta e grupos incrementais.

Preferências de aparência e recomendações ignoradas são gravadas sem reescrever o catálogo. Verificação: flutter analyze sem problemas, 13 testes aprovados. A paginação da interface e do scanner permanece pendente.

Correção: o scanner passou a adicionar os itens processados ao lote antes da transação. Antes, as gravações ocorriam individualmente. flutter analyze sem problemas e 13 testes aprovados.

O scanner consulta arquivos no banco por identificador, mantém lotes na tabela de análise e publica a reconciliação em transação, sem acumular os resultados durante a varredura. Alterações manuais ficam desabilitadas durante a análise. Flutter analyze sem problemas e 14 testes aprovados. Pendente substituir a leitura integral usada pelas telas, paginação e seleção por consulta, agrupamento incremental e ensaio de desempenho real.

Classificações manuais e remoções confirmadas atualizam apenas os registros afetados, em transações. A remoção atualiza o histórico na mesma transação. flutter analyze sem problemas e 15 testes aprovados. Permanecem pendentes a paginação usada pela interface, seleção por consulta, grupos incrementais e validação de desempenho em bibliotecas reais.

Galerias das categorias de produção consultam páginas de 96 itens ao rolar. Selecionar todos armazena a consulta e exceções individuais. A versão 4 do banco mantém um índice incremental de contagem e tamanho por SHA-256. Esse índice ainda não alimenta a tela de duplicatas, que continua agrupando em memória, assim como imagens semelhantes. A inicialização ainda carrega o catálogo completo, e a seleção por consulta é avaliada nessa lista. Testes: flutter analyze sem problemas, 18 testes aprovados e um teste de demonstração omitido na suíte padrão; o teste de seleção passou quando executado com TIDA_DEMO=true. Integração no emulador não executou por falta de espaço para instalar o APK.

Pausa e retomada: progresso e lote parcial são persistidos, a análise pode ser reaberta e retomada, e a sessão interrompida é recuperada ao reiniciar. A biblioteca é percorrida novamente para reconciliar alterações e reaproveitar os dados já analisados. Pausa depende do término do arquivo em processamento. Validação: flutter analyze e flutter test, incluindo testes de interface e persistência; uso com biblioteca real ainda requer dispositivo.

Correção de bloqueio de tela: preservação dos resultados e progresso parciais, retomada automática ao primeiro plano e reconciliação de alterações externas. Pausa manual continua exigindo retomada manual. Validar também em dispositivos físicos Android e iOS.

Validação da correção: teste de reabertura automática, teste de bloqueio/desbloqueio, pausa manual e reconciliação de arquivos removidos aprovados. flutter analyze sem problemas e suíte completa aprovada; o cenário com bloqueio físico segue pendente.

Seleção por tamanho na galeria: comparação maior ou menor que um valor em MB, preservando itens protegidos. OCR de memes: ajuste dos padrões de legenda. Validação: flutter analyze e flutter test iniciados, sem resultado disponível nesta execução; validação em dispositivo pendente.
Detecção local revisada em 06/12/2026. Origem de importação, padrões de câmera e posição das legendas entram na classificação. A próxima análise recalcula os resultados antigos e preserva ajustes manuais. flutter analyze sem problemas. flutter test com 26 aprovados e um omitido. Precisão em galerias reais ainda não medida.
Classificação por EXIF local no Android e iOS. Modelo de celular e parâmetros de captura reforçam Fotos; software de criação identifica memes ou imagens gráficas. Cache atualizado para reanálise. flutter analyze sem problemas, flutter test com 27 aprovados e um omitido. Leitura nativa com arquivos reais em dispositivo ainda pendente.
Correção da retomada em 07/12/2026: a análise retomada parecia travada. O contador ficava parado enquanto as imagens já analisadas eram conferidas, com 3 a 4 consultas por imagem. Imagens sem arquivo local eram analisadas de novo a cada retomada. Agora os registros são carregados em lote por página, os registros salvos na sessão são reaproveitados mesmo sem SHA, o aviso indica a conferência e o progresso deixa de descartar atualizações. flutter analyze sem problemas, flutter test com 28 aprovados e um omitido. Validação em dispositivo com biblioteca real pendente.
Heurísticas revisadas em 07/12/2026 (classificação versão 5):
- Semelhantes: o dHash é dividido em 6 faixas indexadas e os grupos são unidos com union-find. Antes só se comparavam imagens com 16 bits idênticos, e apenas contra o primeiro item do grupo.
- Cópia mantida: protegida, depois mais pixels, original em vez de recebida (WhatsApp/Downloads), arquivo maior, mais nítida e mais antiga.
- Nitidez: calculada com o lado menor normalizado em 64 px.
- Screenshots: reconhecidas pelo subtipo do iOS. O OCR aceita tablets e a horizontal (proporção ≥ 1,3).
- EXIF: qualquer fabricante com modelo e parâmetros de captura conta como foto.
- Baixa resolução: deixa de sugerir GIFs e animações.
flutter analyze sem problemas, flutter test com 35 aprovados e um omitido. Precisão em bibliotecas reais e subtipo em iPhone ainda não validados.
