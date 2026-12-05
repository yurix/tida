import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../scanner/analysis.dart';

class Thumb extends StatefulWidget {
  const Thumb(this.item, {super.key, this.large = false});
  final Item item;
  final bool large;
  @override
  State<Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<Thumb> {
  late final Future<Uint8List?> data = load();
  Future<Uint8List?> load() async {
    final entity = await AssetEntity.fromId(widget.item['id']);
    return entity?.thumbnailDataWithSize(
      ThumbnailSize.square(widget.large ? 1600 : 240),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.item['demo'] != null) {
      return Image.asset(
        'assets/demo/${widget.item['demo']}.jpg',
        fit: BoxFit.cover,
      );
    }
    return FutureBuilder<Uint8List?>(
      future: data,
      builder: (context, s) => s.data == null
          ? const ColoredBox(
              color: Color(0xffdae9e8),
              child: Icon(Icons.image_outlined),
            )
          : Image.memory(
              s.data!,
              fit: widget.large ? BoxFit.contain : BoxFit.cover,
            ),
    );
  }
}
