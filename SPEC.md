# Tida — Especificação para implementação com Codex

## 1. Objetivo

Desenvolva o **Tida**, aplicativo Flutter para Android e iOS destinado à organização, categorização e limpeza inteligente das imagens do dispositivo. Identifique arquivos candidatos à remoção e permita recuperar espaço de maneira segura e intuitiva. Utilize a imagem conceitual anexada como referência visual principal. Todos os números apresentados no mockup são ilustrativos.

## 2. Requisitos tecnológicos

- Flutter e Dart; Material Design 3 (`useMaterial3: true`).
- Clean Architecture feature-first, Riverpod, GoRouter.
- SQLite com Drift; `photo_manager` ou equivalente para acesso à galeria.
- Dart Isolates para processamento intensivo, respeitando as restrições de execução em segundo plano de cada plataforma.
- Processamento prioritariamente offline, sem conta ou API de IA externa.
- Internacionalização com português brasileiro como padrão.
- Temas claro, escuro e padrão do sistema.
- Utilize versões estáveis e compatíveis; consulte a documentação das dependências antes de integrá-las.

## 3. Identidade visual

Interface moderna, minimalista, amigável, profissional e fiel ao mockup. Utilize componentes Material 3, `ColorScheme.fromSeed`, Roboto, Material Icons ou Material Symbols.

| Elemento | Cor |
|---|---|
| Primária | #007C80 |
| Secundária | #4BAFA8 |
| Container primário | #D1F3ED |
| Fundo claro | #F5F9FA |
| Superfície | #FFFFFF |
| Texto principal | #142B32 |
| Fotos | #27AE60 |
| Screenshots | #9254DE |
| Memes | #E84393 |
| GIFs | #2980F2 |
| Fotos repetidas | #009DA5 |

- Cartões arredondados (16–24 dp), botões grandes, espaçamentos de 8, 12, 16 e 24 dp.
- Sombras discretas, transições suaves, feedback de processamento e miniaturas reais.
- Layout responsivo, contraste adequado, acessibilidade e suporte à ampliação de texto.
- Logotipo minimalista que remeta a brilho, limpeza e organização de imagens.
- Evite excesso de elementos decorativos e aparência genérica de aplicativos antigos de limpeza.

## 4. Categorias e regras de classificação

| Categoria | Estratégia |
|---|---|
| Fotos | EXIF, origem, álbum, dimensões e características visuais |
| Screenshots | Álbum, nome quando disponível, dimensões, elementos de interface e OCR quando necessário |
| Memes | OCR, distribuição de texto, características visuais, origem e modelo local quando disponível |
| GIFs | MIME type, extensão, assinatura binária e identificação de animação |
| Outros | Imagens sem classificação suficientemente confiável |
| Fotos repetidas | Duplicatas binárias e grupos de imagens visualmente semelhantes |

Não classifique toda imagem com texto como meme. Diferencie GIFs estáticos e animados. Registre confiança e origem da classificação. Fotos, Screenshots, Memes, GIFs e Outros são categorias principais mutuamente exclusivas; duplicidade é uma propriedade independente. Não contabilize um mesmo arquivo duas vezes nos totais consolidados. Preserve reclassificações manuais.

Duplicatas exatas: SHA-256 do conteúdo original acessível. Imagens semelhantes: pHash, dHash, distância de Hamming, resolução, nitidez, data de captura e similaridade visual. Diferencie explicitamente os dois tipos.

## 5. Dashboard

- Cabeçalho com logotipo Tida e botão de configurações.
- Saudação: “Olá! 👋 Vamos deixar suas imagens mais organizadas?”
- Card em destaque: “2,4 GB podem ser liberados”, com valor real calculado a partir de candidatos à remoção, sem dupla contagem.
- Armazenamento: capacidade total, espaço utilizado, livre, ocupado por imagens e barra de progresso, somente quando as informações estiverem disponíveis pelas APIs da plataforma.
- Botão principal “Limpeza inteligente”, direcionando à revisão das recomendações, nunca à exclusão automática.
- Seção “O que encontramos”, com grade de Fotos, Screenshots, Memes e GIFs e cartão de Fotos repetidas ocupando toda a largura.
- Cada cartão apresenta ícone, nome, quantidade, tamanho e indicador de navegação.

## 6. Tela de categorias

Cartões verticais para Fotos, Screenshots, Memes, GIFs, Repetidas e Outros. Cada cartão contém ícone colorido, quantidade, tamanho, miniaturas empilhadas reais e indicador de navegação. Ao tocar, abrir galeria ou grupos de duplicatas correspondentes.

## 7. Galeria

- Grade responsiva com paginação, cache de miniaturas e visualização em tela cheia.
- Seleção individual, múltipla, selecionar todas e desmarcar todas.
- Ordenação por data, tamanho e confiança da classificação; agrupamento por dia, mês, ano ou álbum quando disponível.
- Reclassificação manual e proteção de arquivos favoritos.
- Barra inferior contextual com quantidade selecionada, espaço recuperável e exclusão mediante confirmação.

## 8. Fotos repetidas

Utilize a terceira tela do mockup como referência. Exiba resumo superior com espaço recuperável e quantidade de candidatos. Cada grupo mostra tipo de duplicidade, quantidade, tamanho total, economia potencial e miniaturas lado a lado.

Recomende a imagem a preservar com base em resolução, nitidez, compressão, metadados e qualidade visual. Destaque-a com borda primária e etiqueta “Manter”. Ela não deve estar selecionada para exclusão. Permita alterar a escolha manualmente.

Pré-selecione apenas candidatos seguros, preferencialmente duplicatas exatas não protegidas. Imagens semelhantes devem receber revisão cuidadosa. Impeça por padrão a remoção de todas as imagens do grupo. Diferencie visualmente seleção para remoção e indicação de preservação.

Rodapé com economia estimada, quantidade selecionada e botão “Remover duplicadas”. Solicite confirmação e respeite a autorização nativa do sistema.

## 9. Limpeza inteligente

Organize recomendações por prioridade: duplicatas exatas, imagens muito semelhantes, screenshots antigos, memes antigos, GIFs grandes, imagens de baixa qualidade ou baixa resolução.

Cada recomendação apresenta justificativa, quantidade, espaço recuperável, confiança, opção de revisar e opção de ignorar. Priorize duplicatas exatas. Idade, tamanho ou baixa resolução isoladamente não tornam uma fotografia descartável. Não exclua automaticamente.

## 10. Tela de análise

Exiba progresso, quantidade analisada, total, etapa atual, categorias identificadas e opções de pausa ou cancelamento quando viáveis. Persista o progresso e mantenha resultados anteriores disponíveis durante novas análises.

Etapas:
1. Indexação da biblioteca.
2. Extração de metadados.
3. Classificação inicial.
4. Identificação de duplicatas exatas.
5. Identificação de imagens semelhantes.
6. Classificação visual.
7. Consolidação dos resultados.

## 11. Motor de classificação

Pipeline híbrido, modular e extensível:

```mermaid
flowchart TD
 A[Biblioteca de imagens] --> B[Indexação e metadados]
 B --> C[Classificação por regras]
 C --> D[SHA-256 e duplicatas exatas]
 D --> E[Hash perceptual e similaridade]
 E --> F[OCR e classificação visual local]
 F --> G[Consolidação e persistência]
 G --> H[Recomendações de limpeza]
```

- Nível 1: metadados e regras de baixo custo.
- Nível 2: hashes criptográficos e perceptuais.
- Nível 3: OCR e modelo de aprendizado de máquina local, preferencialmente TensorFlow Lite ou equivalente.
- Execute níveis custosos somente quando necessário. Utilize índices, agrupamentos e busca aproximada para evitar comparação O(n²) de toda a galeria.
- Não implemente classificadores fictícios. Na ausência de modelo treinado, forneça interface extensível, heurísticas reais e documentação explícita das limitações.
- Separe responsabilidades de classificação, similaridade, avaliação de qualidade e geração de recomendações.

## 12. Arquitetura do projeto

```text
lib/
  main.dart
  app/
    app.dart
    router.dart
    theme/
    localization/
  core/
    database/
    permissions/
    constants/
    errors/
    utils/
    widgets/
    services/
  features/
    onboarding/
    dashboard/
    categories/
    gallery/
    scanner/
    classification/
    duplicates/
    smart_cleaner/
    settings/
    history/
  shared/
    models/
    repositories/
    providers/
    widgets/
assets/
  icons/
  illustrations/
  models/
test/
integration_test/
```

Cada feature deve separar `data/`, `domain/` e `presentation/`. Não concentre regras de negócio nos widgets. Utilize interfaces e injeção de dependências para substituir estratégias de classificação, persistência e acesso à mídia.

## 13. Modelo de dados

Entidade `MediaAsset`, com campos opcionais quando indisponíveis:

```text
id
platformAssetId
fileName
mimeType
fileSize
width
height
createdAt
modifiedAt
albumId
category
classificationConfidence
classificationSource
sha256
perceptualHash
differenceHash
qualityScore
duplicateGroupId
isFavorite
isProtected
isAnimated
analysisStatus
lastAnalyzedAt
```

Entidades adicionais: `DuplicateGroup`, `ScanSession`, `CleaningRecommendation`, `CleaningHistory`, `UserPreferences`. Preserve as correções manuais durante reanálises.

## 14. Navegação

NavigationBar Material 3 com Início, Categorias, Limpeza e Histórico. Configurações pelo cabeçalho do dashboard. Preserve estado de navegação dos destinos principais.

## 15. Onboarding e permissões

Explique organização automática, identificação de duplicatas, recuperação de espaço e controle do usuário antes de solicitar acesso à biblioteca.

Trate permissão concedida, negada, permanentemente negada, acesso limitado, biblioteca vazia e imagens na nuvem indisponíveis localmente. Utilize APIs oficiais Android/iOS e não solicite acesso irrestrito ao sistema de arquivos sem necessidade. Informe quando os resultados representarem somente a parte autorizada da biblioteca.

## 16. Segurança e privacidade

- Processamento local; sem envio de fotos para servidores externos, sem conta obrigatória e sem coleta de conteúdo das imagens.
- Não armazene cópias completas no banco nem registre conteúdo sensível em logs.
- Nenhuma exclusão sem autorização explícita; respeite confirmações do sistema operacional.
- Proteja favoritos e arquivos marcados manualmente.
- Utilize lixeira nativa quando disponível. Informe se a exclusão é irreversível e não prometa recuperação sem suporte da plataforma.

## 17. Desempenho

Considere bibliotecas de 1.000, 10.000 e 50.000 ou mais imagens. Implemente paginação, lazy loading, cache limitado, lotes, isolates, controle de concorrência, cancelamento, persistência incremental e reutilização de hashes. Analise apenas arquivos novos ou modificados e reconcilie remoções externas. Controle consumo de memória e bateria. Evite carregar arquivos completos quando miniaturas forem suficientes; para SHA-256, prefira leitura incremental quando suportada.

## 18. Histórico de limpeza

Exiba data, quantidade removida, espaço recuperado, categorias e resultado. Contabilize como removidos somente arquivos cuja exclusão foi confirmada. Diferencie espaço estimado de espaço efetivamente liberado, inclusive quando houver lixeira.

## 19. Testes

Crie testes unitários de classificação por metadados, SHA-256, hash perceptual, distância de Hamming, agrupamento, recomendação de preservação, cálculo de espaço, deduplicação dos totais e preservação das classificações manuais. Teste também proteção de favoritos e prevenção de exclusão de todos os integrantes de um grupo.

Crie testes de widgets e integração para os fluxos principais, incluindo permissões, seleção e exclusão. Forneça modo demonstrativo separado da produção com dados simulados para validação visual.

## 20. Fases de implementação

### Fase 1 — Interface e arquitetura
Estrutura, tema, navegação, dashboard, categorias, galeria, duplicatas, limpeza inteligente, configurações e dados simulados.

### Fase 2 — Integração real
Permissões, galeria, indexação, banco local, miniaturas, metadados e classificação inicial.

### Fase 3 — Similaridade
SHA-256, pHash, dHash, agrupamento, recomendação da melhor imagem e exclusão segura.

### Fase 4 — Classificação avançada
OCR, classificação de memes, identificação visual de screenshots, avaliação de qualidade e recomendações avançadas.

### Fase 5 — Validação
Testes automatizados, desempenho, permissões, exclusão, compatibilidade Android/iOS e acessibilidade.

**Prioridade do MVP:** implemente primeiro screenshots, GIFs, duplicatas exatas e imagens semelhantes. Deixe a classificação semântica avançada de memes para depois. Preserve o funcionamento offline, sem assinatura de APIs de IA.

## 21. Instruções ao Codex

Antes de iniciar:
1. Inspecione o repositório existente e preserve funcionalidades já implementadas.
2. Analise a imagem conceitual anexada.
3. Identifique dependências necessárias e verifique compatibilidade.
4. Crie ou atualize `SPEC.md`, `ARCHITECTURE.md`, `TASKS.md` e `AGENTS.md`, preservando instruções existentes aplicáveis.

Durante a implementação:
- Entregue código funcional, modular e testável, não apenas pseudocódigo.
- Não use dados fixos em produção nem introduza dependências desnecessárias.
- Execute `flutter analyze` e `flutter test` e corrija os problemas encontrados.
- Atualize `TASKS.md` a cada fase e documente decisões e limitações das plataformas.
- Mantenha fidelidade visual ao mockup.
- Não declare uma funcionalidade concluída quando não houver implementação real ou validação suficiente.

Ao concluir, apresente funcionalidades implementadas, resultados reais dos testes, limitações conhecidas e instruções para executar e compilar. Indique separadamente validações que exigem dispositivo físico ou ambiente de compilação indisponível.

O resultado esperado é um aplicativo funcional, visualmente refinado, eficiente, seguro e preparado para evolução futura.
