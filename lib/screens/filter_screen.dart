import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../core/filter_editor.dart';
import '../core/photo_filters.dart';
import '../core/upsglam_api.dart';
import '../theme/app_theme.dart';
import 'share_screen.dart';

/// Editor: la foto arriba y la tira de filtros abajo. Al tocar por segunda vez
/// el filtro activo se abre el control de intensidad.
class FilterScreen extends StatefulWidget {
  const FilterScreen({
    super.key,
    required this.editor,
    required this.photoPath,
    this.communityId,
  });

  final FilterEditor editor;
  final String photoPath;
  final String? communityId;

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  bool _showOriginal = false;
  bool _adjusting = false;
  bool _submitting = false;
  double _strengthBeforeAdjusting = 0;
  int _paletteBeforeAdjusting = 0;

  /// Estado real del trabajo persistido mientras se espera a la GPU.
  String? _statusLabel;

  /// Último procesamiento persistido, para no repetirlo si la persona vuelve
  /// atrás y continúa con el mismo filtro.
  ProcessingJob? _job;
  String? _jobKey;

  FilterEditor get _editor => widget.editor;

  @override
  void initState() {
    super.initState();
    _editor.loadThumbnails();
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  void _tapFilter(PhotoFilter? filter) {
    if (filter != null && identical(filter, _editor.selected)) {
      setState(() {
        _strengthBeforeAdjusting = _editor.strengthOf(filter);
        _paletteBeforeAdjusting = _editor.paletteOf(filter);
        _adjusting = true;
      });
      return;
    }
    _editor.select(filter);
  }

  void _cancelAdjusting() {
    final filter = _editor.selected;
    if (filter != null && filter.hasPalette) {
      _editor.setPalette(_paletteBeforeAdjusting);
    }
    _editor.setStrength(_strengthBeforeAdjusting);
    setState(() => _adjusting = false);
  }

  Future<void> _next() async {
    final filter = _editor.selected;
    if (filter == null || _submitting) return;
    setState(() {
      _submitting = true;
      _statusLabel = 'Enviando la imagen…';
    });
    try {
      if (_jobKey != _editor.selectionKey) {
        final key = _editor.selectionKey;
        final api = AppServices.instance.api;
        final created = await api.createProcessing(
          filePath: widget.photoPath,
          filter: filter.code,
          parameters: _editor.parameters,
        );
        _job = await api.waitForResult(
          created,
          onStatus: (job) {
            if (mounted) setState(() => _statusLabel = '${job.statusLabel}…');
          },
        );
        _jobKey = key;
      }
      if (!mounted) return;
      setState(() => _submitting = false);
      await _openShare(filter, _job!);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openShare(PhotoFilter filter, ProcessingJob job) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ShareScreen(
            filter: filter,
            preview: _editor.preview!,
            original: _editor.original,
            job: job,
            communityId: widget.communityId,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _editor,
      builder: (context, _) {
        final ready = _editor.preview != null && !_editor.rendering;
        return PopScope(
          canPop: !_adjusting && !_submitting,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _adjusting) _cancelAdjusting();
          },
          child: Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Volver',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _submitting
                    ? null
                    : () => Navigator.maybePop(context),
              ),
              centerTitle: true,
              title: Text(
                _adjusting ? _editor.selected!.name : 'Filtros',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              actions: [
                if (!_adjusting)
                  TextButton(
                    key: const Key('next-button'),
                    onPressed: ready && !_submitting ? _next : null,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          )
                        : const Text(
                            'Siguiente',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                  ),
                const SizedBox(width: 6),
              ],
            ),
            body: SafeArea(
              child: Column(
                children: [
                  Flexible(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: _buildPhoto(),
                    ),
                  ),
                  SizedBox(
                    height: 3,
                    child: _editor.rendering || _submitting
                        ? const LinearProgressIndicator(minHeight: 3)
                        : null,
                  ),
                  if (_editor.error != null) _buildError(),
                  Expanded(
                    flex: 2,
                    child: _adjusting ? _buildAdjustment() : _buildStrip(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPhoto() {
    return AspectRatio(
      aspectRatio: 1,
      child: GestureDetector(
        onLongPressStart: (_) => setState(() => _showOriginal = true),
        onLongPressEnd: (_) => setState(() => _showOriginal = false),
        onLongPressCancel: () => setState(() => _showOriginal = false),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              _showOriginal ? _editor.original : _editor.visibleImage,
              key: const Key('editor-photo'),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              semanticLabel: _editor.selected == null || _showOriginal
                  ? 'Foto original'
                  : 'Foto con filtro ${_editor.selected!.name}',
            ),
            if (_showOriginal)
              const Positioned(
                top: 12,
                left: 12,
                child: _PhotoTag(label: 'Original'),
              ),
            if (_submitting)
              ColoredBox(
                color: const Color(0x99061A3A),
                child: Center(
                  child: Semantics(
                    liveRegion: true,
                    child: _PhotoTag(
                      key: const Key('processing-status'),
                      label: _statusLabel ?? 'Procesando en la GPU…',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: AppColors.goldSoft,
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(_editor.error!, style: const TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: _editor.retry,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStrip() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = (constraints.maxHeight - 56).clamp(64.0, 112.0);
        return Center(
          child: SizedBox(
            height: side + 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: photoFilters.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final filter = index == 0 ? null : photoFilters[index - 1];
                return _FilterTile(
                  key: Key('filter-${filter?.code ?? 'normal'}'),
                  label: filter?.name ?? 'Normal',
                  image: filter == null
                      ? _editor.thumbnail
                      : _editor.thumbnails[filter.code],
                  fallback: _editor.thumbnail,
                  loading: _editor.loadingThumbnails,
                  withoutFace: _editor.withoutFace.contains(filter?.code),
                  selected: identical(filter, _editor.selected),
                  adjustable: filter != null,
                  side: side,
                  onTap: _submitting ? null : () => _tapFilter(filter),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildAdjustment() {
    final filter = _editor.selected!;
    final strength = _editor.strengthOf(filter);
    return Column(
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    filter.strengthLabel(strength),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  Slider(
                    key: const Key('strength-slider'),
                    value: strength,
                    divisions: filter.isDiscrete ? 1 : 100,
                    onChanged: _editor.dragStrength,
                    onChangeEnd: _editor.setStrength,
                  ),
                  if (filter.hasPalette) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (var i = 0; i < duotonePalettes.length; i++)
                          ChoiceChip(
                            key: Key('palette-$i'),
                            selected: _editor.paletteOf(filter) == i,
                            onSelected: (_) => _editor.setPalette(i),
                            avatar: _PaletteSwatch(duotonePalettes[i]),
                            label: Text(duotonePalettes[i].name),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: _cancelAdjusting,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('Cancelar'),
                ),
              ),
            ),
            Expanded(
              child: TextButton(
                onPressed: () => setState(() => _adjusting = false),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Listo',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilterTile extends StatelessWidget {
  const _FilterTile({
    super.key,
    required this.label,
    required this.image,
    required this.fallback,
    required this.loading,
    required this.withoutFace,
    required this.selected,
    required this.adjustable,
    required this.side,
    required this.onTap,
  });

  final String label;

  /// Miniatura real del filtro; `null` mientras la GPU no la entrega.
  final Uint8List? image;
  final Uint8List fallback;
  final bool loading;
  final bool withoutFace;
  final bool selected;
  final bool adjustable;
  final double side;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: side,
          child: Column(
            children: [
              SizedBox(
                height: 24,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? AppColors.navy : AppColors.muted,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w500,
                  ),
                ),
              ),
              Container(
                width: side,
                height: side,
                foregroundDecoration: BoxDecoration(
                  border: selected
                      ? Border.all(color: AppColors.gold, width: 3)
                      : null,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (image != null)
                      Image.memory(
                        image!,
                        fit: BoxFit.cover,
                        cacheWidth: 360,
                        gaplessPlayback: true,
                        excludeFromSemantics: true,
                      )
                    else ...[
                      // Sin resultado de GPU se atenúa el original: no debe
                      // confundirse con el filtro aplicado.
                      Opacity(
                        opacity: 0.25,
                        child: Image.memory(
                          fallback,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                      Center(
                        child: withoutFace
                            ? const Text(
                                'Sin rostro',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              )
                            : loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.cloud_off_rounded,
                                color: AppColors.muted,
                              ),
                      ),
                    ],
                    if (selected && adjustable)
                      const Center(
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: Color(0xB3061A3A),
                          child: Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: AppColors.goldBright,
                          ),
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

/// Muestra los dos colores de una paleta del duotono.
class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch(this.palette);

  final DuotonePalette palette;

  static Color _color(String hex) =>
      Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox.square(
        dimension: 18,
        child: Row(
          children: [
            Expanded(child: ColoredBox(color: _color(palette.low))),
            Expanded(child: ColoredBox(color: _color(palette.high))),
          ],
        ),
      ),
    );
  }
}

class _PhotoTag extends StatelessWidget {
  const _PhotoTag({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xCC061A3A),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
