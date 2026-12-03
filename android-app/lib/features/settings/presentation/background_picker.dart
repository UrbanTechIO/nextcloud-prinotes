import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/glass.dart';

/// A background drawn at phone size and shrunk, so the thumbnail matches the real backdrop.
Widget _thumb(GlassSettings glass, String id) {
  if (id == 'custom' && glass.customPath != null) {
    return Image.file(File(glass.customPath!),
        fit: BoxFit.cover, cacheWidth: 200, errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black26));
  }
  final p = kGlassBackgrounds.firstWhere((b) => b.id == id, orElse: () => kGlassBackgrounds.first);
  return FittedBox(fit: BoxFit.cover, child: SizedBox(width: 400, height: 800, child: GlassBackdrop.preset(p)));
}

class _Tile extends StatelessWidget {
  final String id;
  final bool selected;
  final String? label; // shown on the thumbnail in the gallery
  final Widget child;
  final VoidCallback onTap;
  final double width;
  final double height;
  const _Tile({
    required this.id,
    required this.selected,
    required this.child,
    required this.onTap,
    this.label,
    this.width = 56,
    this.height = 84,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        key: ValueKey('bg-$id'),
        onTap: onTap,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? primary : Colors.white24, width: selected ? 3 : 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Stack(fit: StackFit.expand, children: [
              child,
              if (label != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    color: Colors.black45,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Text(label!, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.white)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The background setting in Settings: one short row, the current background, three more to try, and
/// See all, which opens the gallery with every background in groups.
class BackgroundRow extends ConsumerWidget {
  final Future<void> Function() onPickPhoto;
  const BackgroundRow({super.key, required this.onPickPhoto});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glass = ref.watch(glassProvider);
    final notifier = ref.read(glassProvider.notifier);
    final current = glass.background;
    final at = kGlassBackgrounds.indexWhere((b) => b.id == current);
    // The three backgrounds after the current one (from the start for the user's own photo).
    final others = [
      for (var i = 1; i <= 3; i++) kGlassBackgrounds[(at < 0 ? i - 1 : at + i) % kGlassBackgrounds.length].id,
    ];
    return SizedBox(
      key: const ValueKey('bg-row'),
      height: 100,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        children: [
          for (final id in [current, ...others])
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _Tile(
                id: id,
                selected: id == current,
                onTap: () => notifier.setPreset(id),
                child: _thumb(glass, id),
              ),
            ),
          GestureDetector(
            key: const ValueKey('see-all'),
            onTap: () => showBackgroundGallery(context, onPickPhoto: onPickPhoto),
            child: Container(
              width: 56,
              height: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white38),
              ),
              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.grid_view_rounded, size: 20),
                SizedBox(height: 4),
                Text('See all', style: TextStyle(fontSize: 11)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Every background, in groups. A tap applies it at once, so it shows behind the half see-through sheet.
Future<void> showBackgroundGallery(BuildContext context, {required Future<void> Function() onPickPhoto}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      barrierColor: Colors.black12,
      // Solid enough to read; the chosen background shows above the sheet.
      backgroundColor: const Color(0xFF111A2E).withOpacity(0.96),
      builder: (_) => _Gallery(onPickPhoto: onPickPhoto),
    );

class _Gallery extends ConsumerStatefulWidget {
  final Future<void> Function() onPickPhoto;
  const _Gallery({required this.onPickPhoto});

  @override
  ConsumerState<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends ConsumerState<_Gallery> {
  late String _group = () {
    final bg = ref.read(glassProvider).background;
    if (bg == 'custom') return 'Your photo';
    return kGlassBackgrounds.where((b) => b.id == bg).firstOrNull?.group ?? 'Colour';
  }();

  @override
  Widget build(BuildContext context) {
    final glass = ref.watch(glassProvider);
    final notifier = ref.read(glassProvider.notifier);
    final tiles = <Widget>[
      if (_group != 'Your photo')
        for (final p in kGlassBackgrounds.where((b) => b.group == _group))
          _Tile(
            id: p.id,
            label: p.name,
            selected: glass.background == p.id,
            onTap: () => notifier.setPreset(p.id),
            width: double.infinity,
            height: double.infinity,
            child: _thumb(glass, p.id),
          )
      else ...[
        if (glass.customPath != null)
          _Tile(
            id: 'custom',
            label: 'Your photo',
            selected: glass.background == 'custom',
            onTap: () => notifier.setPreset('custom'),
            width: double.infinity,
            height: double.infinity,
            child: _thumb(glass, 'custom'),
          ),
        _Tile(
          id: 'add-photo',
          label: glass.customPath == null ? 'Add photo' : 'Change photo',
          selected: false,
          onTap: widget.onPickPhoto,
          width: double.infinity,
          height: double.infinity,
          child: const ColoredBox(
              color: Colors.black26, child: Center(child: Icon(Icons.add_photo_alternate_outlined, size: 28))),
        ),
      ],
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Backgrounds', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final g in kBackgroundGroups)
              ChoiceChip(label: Text(g), selected: g == _group, onSelected: (_) => setState(() => _group = g)),
          ]),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.count(
              crossAxisCount: 4, // small tiles: a whole group fits without much scrolling
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.62,
              children: tiles,
            ),
          ),
        ]),
      ),
    );
  }
}
