# Arquitetura

A apresentação Material 3 usa GoRouter e obtém LibraryStore por Riverpod. A galeria resolve miniaturas sob demanda através de photo_manager. O scanner percorre páginas de 64 itens e reutiliza hashes pelo identificador e pela data de modificação. O SHA-256 lê o original em fluxo. O dHash usa uma miniatura reduzida em isolate e distância de Hamming dentro de grupos com prefixo comum. Essa aproximação pode perder pares e sugerir imagens diferentes. Apenas cópias exatas têm seleção inicial.

Drift mantém no SQLite registros JSON de metadados e o último resultado consolidado. A demonstração utiliza outro banco. As imagens de exemplo são recortes da referência fornecida. A interface mantém os resultados consolidados durante uma nova análise. O histórico contabiliza os identificadores retornados pela plataforma, com espaço estimado.
## Análise visual e retomada

O scanner calcula pHash pela DCT de uma miniatura em escala de cinza e estima nitidez pela variância do Laplaciano. O agrupamento aproximado consulta até 64 representantes por prefixo de dHash e valida a distância entre pHashes quando disponíveis. As categorias ambíguas passam por OCR latino local com ML Kit embarcado no Android e Vision no iOS. A classificação combina posição e conteúdo de legendas, proporção da imagem e sinais de interface. O SQLite guarda categoria, origem e estimativa heurística de confiança. O texto reconhecido fica apenas em memória. A identificação semântica de memes cobre padrões de legenda em português e inglês e pode deixar casos ambíguos em Outros.

Ao retomar, o índice é percorrido novamente para refletir inserções e remoções. Metadados calculados são reaproveitados por identificador, versão do algoritmo e data de modificação. A posição exibida da sessão é persistida a cada página. O painel consulta a capacidade do volume local por StatFs ou FileManager. No Android 11 ou posterior a confirmação de remoção usa a lixeira do MediaStore.

A análise usa um isolate reutilizado por sessão e pausa quando o aplicativo sai de primeiro plano. O cache global de imagens é limitado a 32 MiB. Os grupos calculados são reutilizados até a biblioteca mudar. A biblioteca ainda é carregada integralmente em memória e a persistência mantém JSON consolidado, portanto a migração para tabelas indexadas e paginação permanece necessária.

A versão 2 do banco migra os itens do JSON consolidado para uma tabela assets com índices. A API oferece consultas paginadas. A interface ainda usa o método compatível que recupera todos os itens, e a gravação ainda sincroniza o conjunto completo. A migração de tela, scanner e seleção para operação paginada continua pendente.

As entradas do cache de análise e o progresso da sessão são gravados juntos a cada página de até 64 itens. O catálogo publicado só é substituído quando a análise termina. Ao pausar, o lote concluído é salvo antes da interrupção. Um encerramento inesperado pode exigir o reprocessamento da parte ainda não gravada.

A versão 3 adiciona uma tabela de análise separada. Cada página de resultados é gravada em transação e a publicação substitui o catálogo em uma única transação, conciliando remoções externas. O scanner consulta registros anteriores individualmente e não acumula os resultados na varredura. A interface ainda carrega a biblioteca completa após a publicação.

A versão 4 mantém resumos de duplicatas exatas por SHA-256 por meio de gatilhos SQLite. A galeria de categorias consulta páginas de 96 itens ao rolar e a seleção de todos usa um filtro com exceções. A tela de duplicatas ainda utiliza agrupamento em memória e o catálogo completo permanece carregado pela interface.

A versão 5 preserva a análise parcial ao bloquear a tela. No retorno, uma nova passagem pela biblioteca confere os identificadores e reaproveita registros temporários com metadados correspondentes. A tabela scan_seen permite descartar arquivos removidos antes da publicação, sem apagar os resultados já processados durante a retomada. Pausas causadas pelo ciclo de vida retomam automaticamente no primeiro plano; pausas escolhidas pelo usuário aguardam ação manual.
