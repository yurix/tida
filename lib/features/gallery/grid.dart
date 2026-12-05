import 'package:flutter/material.dart';

import '../scanner/analysis.dart';
import '../../core/store.dart';

class GalleryGrid extends StatelessWidget {
  const GalleryGrid({
    required this.items,
    required this.group,
    required this.tile,
    super.key,
  });
  final List<Item> items;
  final String group;
  final Widget Function(Item) tile;
  String section(Item item) {
    if (group == 'Álbum') return item['album'] ?? 'Álbum indisponível';
    if (group == 'Sem grupos') return '';
    final date = DateTime.fromMillisecondsSinceEpoch(item['date'] ?? 0);
    final month = date.month.toString().padLeft(2, '0');
    return switch (group) {
      'Ano' => '${date.year}',
      'Mês' => '$month/${date.year}',
      _ => '${date.day}/$month/${date.year}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final sections = <String, List<Item>>{};
    for (final item in items) {
      sections.putIfAbsent(section(item), () => []).add(item);
    }
    return CustomScrollView(
      slivers: [
        for (final entry in sections.entries) ...[
          if (entry.key.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(entry.key),
              ),
            ),
          SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              crossAxisSpacing: 3,
              mainAxisSpacing: 3,
            ),
            delegate: SliverChildBuilderDelegate(
              (c, i) => tile(entry.value[i]),
              childCount: entry.value.length,
            ),
          ),
        ],
      ],
    );
  }
}

/// Loads category rows as the user scrolls.
class PagedGallery extends StatefulWidget {
  const PagedGallery({
    super.key,
    required this.store,
    required this.category,
    required this.sort,
    required this.group,
    required this.tile,
  });
  final LibraryStore store;
  final String category;
  final String sort;
  final String group;
  final Widget Function(Item) tile;

  @override
  State<PagedGallery> createState() => _PagedGalleryState();
}

class _PagedGalleryState extends State<PagedGallery> {
  static const pageSize = 96;
  final List<Item> items = [];
  bool loading = false;
  bool hasMore = true;
  Object? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    loadMore();
  }

  @override
  void didUpdateWidget(PagedGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.category != oldWidget.category ||
        widget.sort != oldWidget.sort ||
        widget.store != oldWidget.store) {
      generation++;
      items.clear();
      hasMore = true;
      loading = false;
      loadMore();
    }
  }

  Future<void> loadMore() async {
    if (loading || !hasMore) return;
    final request = generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await widget.store.page(
        category: widget.category,
        sort: widget.sort,
        limit: pageSize,
        offset: items.length,
      );
      if (!mounted || request != generation) return;
      setState(() {
        items.addAll(page);
        hasMore = page.length == pageSize;
        loading = false;
      });
    } catch (exception) {
      if (!mounted || request != generation) return;
      setState(() {
        error = exception;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty && error != null) {
      return Center(
        child: TextButton(
          onPressed: loadMore,
          child: const Text('Tentar novamente'),
        ),
      );
    }
    if (items.isEmpty) {
      return const Center(child: Text('Nenhuma imagem nesta categoria'));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (event) {
        if (event.metrics.extentAfter < 500) loadMore();
        return false;
      },
      child: GalleryGrid(items: items, group: widget.group, tile: widget.tile),
    );
  }
}
