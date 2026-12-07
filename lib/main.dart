import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart' hide Thumb;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart';

import 'core/store.dart';
import 'features/scanner/analysis.dart';
import 'features/scanner/scan.dart';
import 'features/gallery/thumb.dart';
import 'features/gallery/grid.dart';

const demo = bool.fromEnvironment('TIDA_DEMO');
final database = Provider((ref) => LibraryStore(demo: demo));
typedef ScanTask = Future<void> Function(
  LibraryStore store,
  void Function(int, int) progress,
  bool Function() paused,
);
final scanTaskProvider = Provider<ScanTask>((ref) => scan);
final libraryPermissionProvider = Provider<Future<PermissionState> Function()>(
  (ref) =>
      () =>
          PhotoManager.requestPermissionExtend(requestOption: permissionOption),
);
const teal = Color(0xff007c80);
const labels = ['Início', 'Categorias', 'Limpeza', 'Histórico'];
const icons = [
  Icons.photo_rounded,
  Icons.screenshot_rounded,
  Icons.sentiment_satisfied_alt,
  Icons.gif_box,
  Icons.collections_outlined,
  Icons.copy_all,
];
const colors = [
  Color(0xff27ae60),
  Color(0xff9254de),
  Color(0xffe84393),
  Color(0xff2980f2),
  Colors.blueGrey,
  Color(0xff009da5),
];
void main() => runApp(const ProviderScope(child: Tida()));

class Tida extends ConsumerStatefulWidget {
  const Tida({super.key});
  @override
  ConsumerState<Tida> createState() => _TidaState();
}

class _TidaState extends ConsumerState<Tida> with WidgetsBindingObserver {
  List<Item> items = [], history = [];
  final ignored = <String>{};
  String theme = 'system', notice = '';
  int done = 0, total = 0;
  bool scanning = false, cancel = false, loaded = false;
  final selected = <String>{}, keepers = <String, String>{};
  String? selectedQuery;
  final selectionExceptions = <String>{};

  bool isSelected(Item item) {
    final query = selectedQuery;
    if (query == null) return selected.contains(item['id']);
    return item['protected'] != true &&
        (item['category'] == query ||
            recommended(item, query, DateTime.now())) &&
        !selectionExceptions.contains(item['id']);
  }

  void setSelected(Item item, bool value) {
    if (selectedQuery == null) {
      if (value) {
        selected.add(item['id']);
      } else {
        selected.remove(item['id']);
      }
    } else {
      if (value) {
        selectionExceptions.remove(item['id']);
      } else {
        selectionExceptions.add(item['id']);
      }
    }
  }

  void clearSelection() {
    selected.clear();
    selectedQuery = null;
    selectionExceptions.clear();
  }

  int get selectedCount =>
      selectedQuery == null ? selected.length : items.where(isSelected).length;
  late final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (c, s) => screen(c, 'Início')),
      GoRoute(
        path: '/view/:page',
        builder: (c, s) => screen(c, s.pathParameters['page']!),
      ),
    ],
  );
  LibraryStore get db => ref.read(database);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PaintingBinding.instance.imageCache.maximumSizeBytes = 32 << 20;
    load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      appInForeground = true;
      resumeIfNeeded();
      return;
    }
    if ((state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached)) {
      appInForeground = false;
      if (scanning && !cancel) {
        setState(() {
          resumeOnForeground = true;
          cancel = true;
          interrupted = true;
        });
      }
    }
  }

  bool appInForeground = true;
  bool resumeOnForeground = false;

  void resumeIfNeeded() {
    if (!appInForeground || !resumeOnForeground || scanning || !interrupted) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !appInForeground ||
          !resumeOnForeground ||
          scanning ||
          !interrupted) {
        return;
      }
      resumeOnForeground = false;
      analyze();
    });
  }

  @override
  void dispose() {
    cancel = true;
    WidgetsBinding.instance.removeObserver(this);
    signal.dispose();
    super.dispose();
  }

  List<List<Item>>? _exactGroups;
  List<List<Item>>? _similarGroups;
  List<List<Item>> duplicateGroups({bool similar = false}) {
    if (similar) return _similarGroups ??= groups(items, similar: true);
    return _exactGroups ??= groups(items);
  }

  int catalogRevision = 0;
  void invalidateGroups() {
    catalogRevision++;
    _exactGroups = null;
    _similarGroups = null;
  }

  List<int>? capacity;
  String sort = 'date', group = 'Sem grupos';
  bool interrupted = false;
  Future<void> load() async {
    if (!demo) {
      try {
        capacity = await const MethodChannel('tida/local')
            .invokeListMethod<int>('storage');
      } on MissingPluginException {
        capacity = null;
      } on PlatformException {
        capacity = null;
      }
      final session = await db.read('session');
      interrupted = session['active'] == true;
      resumeOnForeground =
          interrupted && session['resumeAutomatically'] == true;
      if (interrupted) {
        done = session['done'] ?? 0;
        total = session['total'] ?? 0;
        notice = 'Análise interrompida após $done de $total imagens.';
      }
    }
    final state = await db.read('library');
    items = List<Item>.from(state['items'] ?? []);
    history = List<Item>.from(state['history'] ?? []);
    ignored.addAll(List<String>.from(state['ignored'] ?? []));
    theme = state['theme'] ?? 'system';
    if (!demo && items.isNotEmpty) {
      final permission = await PhotoManager.getPermissionState(
        requestOption: permissionOption,
      );
      if (permission != PermissionState.authorized) {
        items = [];
        notice = 'Analise a biblioteca para atualizar as imagens autorizadas.';
      }
    }
    if (demo && state.isEmpty) {
      items = List.generate(
        18,
        (n) => {
          'id': 'demo$n',
          'name': 'Imagem ${n + 1}',
          'demo': n % 3,
          'category': categories[n % 5],
          'pixels': 12000000,
          'size': 2100000 + n * 2000,
          'protected': false,
          'sha': 'grupo${n % 3}',
          'date': 0,
        },
      );
    }
    if (!mounted) return;
    setState(() => loaded = true);
    resumeIfNeeded();
  }

  Future<void> save() => db.save('library', {
    'items': items,
    'history': history,
    'theme': theme,
    'ignored': ignored.toList(),
  });
  Future<void> savePreferences() => db.savePreferences({
    'history': history,
    'theme': theme,
    'ignored': ignored.toList(),
  });
  Future<void> analyze() async {
    if (scanning || demo) return;
    setState(() {
      scanning = true;
      cancel = false;
      if (!interrupted) done = total = 0;
      notice = 'Solicitando acesso à biblioteca…';
    });
    try {
      final access = await ref.read(libraryPermissionProvider)();
      if (!mounted) return;
      if (!access.hasAccess) {
        setState(() {
          items = [];
          notice = 'Acesso negado. Autorize a biblioteca nas configurações.';
        });
        return;
      }
      final resuming = interrupted;
      setState(
        () => notice = access == PermissionState.limited
            ? 'Apenas as imagens autorizadas estão visíveis.'
            : resuming
            ? 'Retomando: conferindo as imagens já analisadas…'
            : 'Biblioteca autorizada.',
      );
      await ref.read(scanTaskProvider)(db, (d, t) {
        if (!mounted) return;
        if (d != done && (d % 8 == 0 || d == 1 || d == t || d - done >= 8) ||
            t != total) {
          setState(() {
            done = d;
            total = t;
          });
        }
      }, () => cancel);
      final published = await db.read('library');
      if (!mounted) return;
      setState(() {
        items = List<Item>.from(published['items'] ?? []);
        invalidateGroups();
        clearSelection();
        if (items.isEmpty) notice = 'A biblioteca autorizada está vazia.';
      });
      await savePreferences();
      interrupted = false;
    } on ScanPaused {
      if (!mounted) return;
      await db.setScanResumeMode(resumeOnForeground);
      final session = await db.read('session');
      if (!mounted) return;
      setState(() {
        interrupted = true;
        done = session['done'] ?? 0;
        total = session['total'] ?? 0;
        notice = 'Análise pausada. Retome quando quiser.';
      });
    } catch (e) {
      if (!mounted) return;
      resumeOnForeground = false;
      await db.setScanResumeMode(false);
      final session = await db.read('session');
      if (!mounted) return;
      setState(() {
        interrupted = session['active'] == true;
        notice = 'Não foi possível concluir a análise. Tente novamente.';
      });
    } finally {
      if (mounted) {
        setState(() => scanning = false);
        resumeIfNeeded();
      }
    }
  }

  void go(String p) {
    clearSelection();
    if (p == 'Fotos repetidas') {
      for (final g in duplicateGroups()) {
        selected.addAll(
          g
              .where((i) => i != keeper(g) && i['protected'] != true)
              .map((i) => i['id'] as String),
        );
      }
    }
    router.push('/view/${Uri.encodeComponent(p)}');
  }

  Item keeper(List<Item> g) => g.firstWhere(
    (i) => i['id'] == keepers[g.first['id']],
    orElse: () => g.first,
  );
  List<Item> get safe => duplicateGroups()
      .expand((g) => g.skip(1).where((i) => i['protected'] != true))
      .toList();
  Future<void> remove(BuildContext c) async {
    final ids = selectedQuery == null
        ? {...selected}
        : items.where(isSelected).map((i) => i['id'] as String).toSet();
    for (final i in items.where((i) => i['protected'] == true)) {
      ids.remove(i['id']);
    }
    for (final g in [...duplicateGroups(), ...duplicateGroups(similar: true)]) {
      if (g.every((i) => ids.contains(i['id']))) ids.remove(keeper(g)['id']);
    }
    if (ids.isEmpty) {
      ScaffoldMessenger.of(c).showSnackBar(
        const SnackBar(
          content: Text('Mantenha ao menos uma imagem de cada grupo.'),
        ),
      );
      return;
    }
    final trash =
        !demo &&
        defaultTargetPlatform == TargetPlatform.android &&
        (await const MethodChannel('tida/local')
                .invokeMethod<bool>('trashSupported') ??
            false);
    if (!c.mounted) return;
    final ok = await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text('Remover ${ids.length} imagens?'),
        content: Text(
          trash ? 'As imagens serão movidas para a lixeira do Android.' : 'A exclusão pode ser definitiva. A disponibilidade da lixeira depende do dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final entities = <AssetEntity>[];
      if (!demo) {
        for (final id in ids.toList()) {
          final e = await AssetEntity.fromId(id);
          if (e == null || e.isFavorite) {
            ids.remove(id);
          } else {
            entities.add(e);
          }
        }
      }
      if (!demo) {
        for (final group in [
          ...duplicateGroups(),
          ...groups(items, similar: true),
        ]) {
          final candidates = group.where((i) => ids.contains(i['id'])).toList();
          if (candidates.isEmpty) continue;
          var hasSurvivor = false;
          for (final survivor in group.where((i) => !ids.contains(i['id']))) {
            if (await AssetEntity.fromId(survivor['id']) != null) {
              hasSurvivor = true;
              break;
            }
          }
          if (!hasSurvivor) ids.remove(candidates.first['id']);
        }
        entities.removeWhere((e) => !ids.contains(e.id));
      }
      final removed = demo
          ? ids.toList()
          : ids.isEmpty
          ? <String>[]
          : trash
          ? await PhotoManager.editor.android.moveToTrash(entities)
          : await PhotoManager.editor.deleteWithIds(ids.toList());
      final actual = items.where((i) => removed.contains(i['id'])).toList();
      setState(() {
        history.insert(0, {
          'date': DateTime.now().toLocal().toString().substring(0, 16),
          'count': actual.length,
          'categories': actual.map((i) => i['category']).toSet().toList(),
          'result': actual.length == ids.length
              ? 'Concluída'
              : actual.isEmpty
              ? 'Cancelada'
              : 'Parcial',
          'size': sizeOf(actual),
        });
        items.removeWhere((i) => removed.contains(i['id']));
        invalidateGroups();
        clearSelection();
      });
      if (demo) {
        await save();
      } else {
        await db.removeAssets(removed, {
          'history': history,
          'theme': theme,
          'ignored': ignored.toList(),
        });
      }
    } catch (_) {
      setState(() => notice = 'O sistema não confirmou a remoção.');
    }
  }

  @override
  Widget build(BuildContext c) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    title: 'Tida',
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    themeMode: ThemeMode.values.byName(theme),
    theme: style(Brightness.light),
    darkTheme: style(Brightness.dark),
    routerConfig: router,
  );
  final signal = ValueNotifier(0);
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    signal.value++;
  }

  ThemeData style(Brightness b) => ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: ColorScheme.fromSeed(
      seedColor: teal,
      brightness: b,
    ).copyWith(primary: b == Brightness.light ? teal : const Color(0xff79dbd4)),
    scaffoldBackgroundColor: b == Brightness.light
        ? const Color(0xfff5f9fa)
        : null,
    cardTheme: CardThemeData(
      elevation: 0,
      color: b == Brightness.light ? Colors.white : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
  Widget screen(BuildContext c, String page) => ListenableBuilder(
    listenable: signal,
    builder: (c, _) {
      final tab = labels.indexOf(page),
          dups = page == 'Fotos repetidas',
          gallery =
              categories.contains(page) || reviewReasons.containsKey(page),
          filtered = items
              .where(
                (i) =>
                    i['category'] == page ||
                    recommended(i, page, DateTime.now()),
              )
              .toList();
      if (gallery && (demo || !categories.contains(page))) {
        filtered.sort(
          (a, b) => ((b[sort] ?? 0) as num).compareTo(a[sort] ?? 0),
        );
      }
      Widget tile(String name, {bool compact = false}) {
        final n = categories.indexOf(name),
            ix = n < 0 ? 5 : n,
            list = n < 0
                ? duplicateGroups().expand((g) => g).toList()
                : items.where((i) => i['category'] == name).toList();
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => go(name),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors[ix].withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icons[ix], color: colors[ix]),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${list.length} itens · ${bytesLabel(sizeOf(list))}',
                          style: Theme.of(c).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (!compact && list.isNotEmpty)
                    SizedBox.square(
                      dimension: 50,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: Thumb(
                          list.first,
                          key: ValueKey(list.first['id']),
                        ),
                      ),
                    ),
                  if (!compact) const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        );
      }

      Widget galleryTile(Item i) {
        return Stack(
          fit: StackFit.expand,
          children: [
            InkWell(
              onTap: () => showDialog(
                context: c,
                builder: (_) => Dialog(
                  child: InteractiveViewer(child: Thumb(i, large: true)),
                ),
              ),
              child: Thumb(i, key: ValueKey(i['id'])),
            ),
            Positioned(
              right: 0,
              top: 0,
              child: Checkbox(
                value: isSelected(i),
                onChanged: i['protected'] == true
                    ? null
                    : (v) => setState(() => setSelected(i, v == true)),
              ),
            ),
          ],
        );
      }

      Widget heading(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          t,
          style: Theme.of(c).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      );
      Widget hero() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xffd1f3ed), Color(0xff9edee0)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            const Icon(Icons.auto_awesome, color: teal),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${bytesLabel(sizeOf(safe))} podem ser liberados',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 22,
                  color: Color(0xff142b32),
                ),
              ),
            ),
            const Icon(Icons.photo_library_rounded, size: 46, color: teal),
          ],
        ),
      );
      final body = <Widget>[];
      if (page == 'Início') {
        body.addAll([
          heading('Olá! 👋'),
          const Text('Vamos deixar suas imagens mais organizadas?'),
          const SizedBox(height: 16),
          if (capacity case [final total, final free]
              when total > 0 && free >= 0 && free <= total)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Armazenamento do celular'),
                    LinearProgressIndicator(value: (total - free) / total),
                    Text(
                      '${bytesLabel(total - free)} em uso · ${bytesLabel(free)} livres de ${bytesLabel(total)}',
                    ),
                  ],
                ),
              ),
            ),
          hero(),
          Card(
            child: ListTile(
              title: const Text('Imagens da biblioteca'),
              subtitle: Text('${items.length} imagens analisadas'),
              trailing: Text(bytesLabel(sizeOf(items))),
            ),
          ),
          FilledButton.icon(
            onPressed: () => go('Limpeza'),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Limpeza inteligente'),
          ),
          heading('O que encontramos'),
          LayoutBuilder(
            builder: (c, b) => Wrap(
              children: [
                for (final name in categories.take(4))
                  SizedBox(
                    width: b.maxWidth / (b.maxWidth < 330 ? 1 : 2),
                    child: tile(name, compact: true),
                  ),
              ],
            ),
          ),
          tile('Fotos repetidas'),
          if (!demo)
            OutlinedButton(
              onPressed: () => go('Análise'),
              child: Text(scanning ? 'Ver análise' : 'Analisar biblioteca'),
            ),
        ]);
      } else if (page == 'Categorias') {
        body.addAll([
          const Text(
            'Explore suas imagens por tipo e decida o que manter ou remover.',
          ),
          for (final name in [...categories, 'Fotos repetidas']) tile(name),
        ]);
      } else if (page == 'Análise') {
        body.addAll([
          heading('Sua biblioteca fica no dispositivo'),
          const Text(
            'Autorize o acesso para organizar suas imagens e encontrar cópias. Você revisa cada remoção.',
          ),
          if (scanning || interrupted)
            LinearProgressIndicator(
              value: total == 0 ? null : (done / total).clamp(0.0, 1.0),
            ),
          if (scanning || interrupted)
            Text('$done de $total imagens analisadas'),
          if (interrupted && !scanning)
            const Text(
              'Ao retomar, a biblioteca será verificada novamente e os resultados salvos serão reaproveitados.',
            ),
          FilledButton(
            onPressed: scanning && cancel
                ? null
                : scanning
                ? () => setState(() {
                    resumeOnForeground = false;
                    cancel = true;
                    interrupted = true;
                  })
                : analyze,
            child: Text(
              scanning
                  ? (cancel ? 'Pausando…' : 'Pausar análise')
                  : interrupted
                  ? 'Retomar análise'
                  : 'Autorizar e analisar',
            ),
          ),
          TextButton(
            onPressed: PhotoManager.openSetting,
            child: const Text('Configurações de acesso'),
          ),
        ]);
      } else if (page == 'Limpeza') {
        body.addAll([
          hero(),
          heading('Revisar recomendações'),
          tile('Fotos repetidas'),
          const Text(
            'Cópias idênticas são sugeridas primeiro. Compare as imagens semelhantes antes de selecionar.',
          ),
          for (final rule in reviewReasons.keys.where(
            (r) => !ignored.contains(r),
          ))
            Builder(
              builder: (context) {
                final list = items
                    .where((i) => recommended(i, rule, DateTime.now()))
                    .toList();
                if (list.isEmpty) return const SizedBox.shrink();
                return Card(
                  child: ListTile(
                    onTap: () => go(rule),
                    title: Text(rule),
                    subtitle: Text(
                      '${reviewReasons[rule]}\n${list.length} itens · ${bytesLabel(sizeOf(list))}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Ignorar recomendação',
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        setState(() => ignored.add(rule));
                        await savePreferences();
                      },
                    ),
                  ),
                );
              },
            ),
        ]);
      } else if (dups) {
        body.add(hero());
        for (final similar in [false, true]) {
          for (final g in duplicateGroups(similar: similar)) {
            final keep = keeper(g);
            body.add(
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${g.length} fotos ${similar ? 'semelhantes' : 'idênticas'} · ${bytesLabel(sizeOf(g))}',
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final i in g)
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: Column(
                                  children: [
                                    SizedBox.square(
                                      dimension: 84,
                                      child: Thumb(i, key: ValueKey(i['id'])),
                                    ),
                                    if (i == keep)
                                      const Chip(label: Text('Manter'))
                                    else
                                      Row(
                                        children: [
                                          Checkbox(
                                            value: isSelected(i),
                                            onChanged: i['protected'] == true
                                                ? null
                                                : (v) => setState(
                                                    () => setSelected(
                                                      i,
                                                      v == true,
                                                    ),
                                                  ),
                                          ),
                                          IconButton(
                                            tooltip: 'Manter esta imagem',
                                            icon: const Icon(
                                              Icons.shield_outlined,
                                            ),
                                            onPressed: () => setState(() {
                                              keepers[g.first['id']] = i['id'];
                                              setSelected(i, false);
                                            }),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
        }
        if (body.length == 1) body.add(heading('Nenhuma repetição encontrada'));
      } else if (page == 'Histórico') {
        if (history.isEmpty) body.add(heading('Nenhuma limpeza realizada'));
        for (final h in history) {
          body.add(
            Card(
              child: ListTile(
                title: Text("${h['count']} imagens removidas"),
                subtitle: Text(
                  "${h['date']} · ${bytesLabel(h['size'])} estimados\n${h['result'] ?? ''} ${(h['categories'] as List?)?.join(', ') ?? ''}",
                ),
              ),
            ),
          );
        }
      } else if (page == 'Configurações') {
        body.add(heading('Aparência'));
        for (final mode in ThemeMode.values) {
          body.add(
            ListTile(
              title: Text(['Sistema', 'Claro', 'Escuro'][mode.index]),
              trailing: theme == mode.name ? const Icon(Icons.check) : null,
              onTap: () async {
                setState(() => theme = mode.name);
                await savePreferences();
              },
            ),
          );
        }
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(
            page == 'Início' ? '✦  Tida' : page,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            if (page == 'Início')
              IconButton(
                tooltip: 'Configurações',
                onPressed: () => go('Configurações'),
                icon: const Icon(Icons.settings_outlined),
              ),
            if (gallery)
              PopupMenuButton<String>(
                icon: const Icon(Icons.sort),
                tooltip: 'Ordenar ou agrupar',
                onSelected: (value) => setState(() {
                  if (['date', 'size', 'confidence'].contains(value)) {
                    sort = value;
                  } else {
                    group = value;
                  }
                }),
                itemBuilder: (_) => [
                  for (final entry in {
                    'date': 'Mais recentes',
                    'size': 'Maior tamanho',
                    'confidence': 'Maior confiança',
                  }.entries)
                    PopupMenuItem(value: entry.key, child: Text(entry.value)),
                  const PopupMenuDivider(),
                  for (final option in [
                    'Sem grupos',
                    'Dia',
                    'Mês',
                    'Ano',
                    'Álbum',
                  ])
                    PopupMenuItem(value: option, child: Text(option)),
                ],
              ),
            if (gallery && selectedCount > 0 && !scanning)
              PopupMenuButton<String>(
                tooltip: 'Organizar seleção',
                onSelected: (action) async {
                  final changed = items.where((i) => isSelected(i)).toList();
                  setState(() {
                    for (final i in items.where((i) => isSelected(i))) {
                      if (action == 'Proteger') {
                        i['protected'] = true;
                        i['manualProtection'] = true;
                      } else {
                        i['manual'] = true;
                        i['confidence'] = 1.0;
                        i['source'] = 'Manual';
                        i['category'] = action;
                      }
                    }
                    clearSelection();
                    invalidateGroups();
                  });
                  if (demo) {
                    await save();
                  } else {
                    await db.updateAssets(changed);
                  }
                },
                itemBuilder: (_) => [
                  for (final action in ['Proteger', ...categories])
                    PopupMenuItem(value: action, child: Text(action)),
                ],
              ),
            if (gallery && !scanning)
              IconButton(
                tooltip: 'Selecionar por tamanho',
                icon: const Icon(Icons.filter_alt_outlined),
                onPressed: () async {
                  final controller = TextEditingController();
                  var greater = true;
                  final result = await showDialog<(bool, double)>(
                    context: c,
                    builder: (dialogContext) => StatefulBuilder(
                      builder: (context, update) => AlertDialog(
                        title: const Text('Selecionar por tamanho'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DropdownButton<bool>(
                              value: greater,
                              items: const [
                                DropdownMenuItem(
                                  value: true,
                                  child: Text('Maior que'),
                                ),
                                DropdownMenuItem(
                                  value: false,
                                  child: Text('Menor que'),
                                ),
                              ],
                              onChanged: (value) =>
                                  update(() => greater = value!),
                            ),
                            TextField(
                              controller: controller,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Tamanho em MB',
                              ),
                            ),
                          ],
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('Cancelar'),
                          ),
                          TextButton(
                            onPressed: () {
                              final value = double.tryParse(
                                controller.text.replaceAll(',', '.'),
                              );
                              if (value != null &&
                                  value.isFinite &&
                                  value >= 0) {
                                Navigator.pop(dialogContext, (greater, value));
                              }
                            },
                            child: const Text('Selecionar'),
                          ),
                        ],
                      ),
                    ),
                  );
                  controller.dispose();
                  if (result == null || !mounted) return;
                  setState(() {
                    clearSelection();
                    for (final item in filtered) {
                      final size = item['size'] as int?;
                      if (item['protected'] != true &&
                          size != null &&
                          (result.$1
                              ? size > result.$2 * 1000000
                              : size < result.$2 * 1000000)) {
                        selected.add(item['id']);
                      }
                    }
                  });
                },
              ),
            if (gallery)
              IconButton(
                tooltip: 'Alternar seleção de todas',
                onPressed: () => setState(() {
                  if (selectedCount == 0) {
                    selectedQuery = page;
                    selectionExceptions.clear();
                  } else {
                    clearSelection();
                  }
                }),
                icon: const Icon(Icons.select_all),
              ),
          ],
        ),
        body: !loaded
            ? const Center(child: CircularProgressIndicator())
            : gallery
            ? filtered.isEmpty
                  ? const Center(child: Text('Nenhuma imagem nesta categoria'))
                  : (demo || !categories.contains(page))
                  ? GalleryGrid(
                      items: filtered,
                      group: group,
                      tile: galleryTile,
                    )
                  : PagedGallery(
                      key: ValueKey('$page/$catalogRevision'),
                      store: db,
                      category: page,
                      sort: sort,
                      group: group,
                      tile: galleryTile,
                    )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (demo) const Text('Modo demonstrativo'),
                  if (notice.isNotEmpty) Text(notice),
                  ...body,
                ],
              ),
        bottomNavigationBar: tab >= 0
            ? NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (n) {
                  clearSelection();
                  router.go(n == 0 ? '/' : '/view/${labels[n]}');
                },
                destinations: [
                  for (var n = 0; n < 4; n++)
                    NavigationDestination(
                      icon: Icon(
                        [
                          Icons.home_outlined,
                          Icons.grid_view,
                          Icons.auto_awesome_outlined,
                          Icons.history,
                        ][n],
                      ),
                      label: labels[n],
                    ),
                ],
              )
            : gallery || dups
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.icon(
                    onPressed: selectedCount == 0 || scanning
                        ? null
                        : () => remove(c),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(
                      '${dups ? 'Remover duplicadas' : 'Remover'} · $selectedCount · ${bytesLabel(sizeOf(items.where((i) => isSelected(i))))}',
                    ),
                  ),
                ),
              )
            : null,
      );
    },
  );
}
