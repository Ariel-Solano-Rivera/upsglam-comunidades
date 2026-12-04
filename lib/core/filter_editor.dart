import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'photo_filters.dart';
import 'upsglam_api.dart';

typedef RenderPreview =
    Future<FilterPreview> Function(
      Uint8List image,
      String filter,
      Map<String, dynamic> parameters,
    );

/// Estado del editor: miniaturas por filtro y vista previa de la foto elegida.
///
/// Todas las imágenes filtradas provienen del servicio GPU. Si este falla se
/// conserva la foto original y se expone [error]; nunca se imita el filtro.
class FilterEditor extends ChangeNotifier {
  FilterEditor({
    required this.original,
    required this.thumbnail,
    required this.render,
  });

  final Uint8List original;
  final Uint8List thumbnail;
  final RenderPreview render;

  static const _noFace = 'NO_FACE_DETECTED';

  final Map<String, Uint8List> thumbnails = {};

  /// Filtros que no pueden aplicarse a esta foto porque no tiene rostros.
  final Set<String> withoutFace = {};
  final Map<String, double> _strengths = {};
  final Map<String, int> _palettes = {};
  final Map<String, FilterPreview> _previews = {};

  PhotoFilter? _selected;
  bool _rendering = false;
  bool _loadingThumbnails = false;
  bool _disposed = false;
  String? _error;

  /// Identifica la última petición: una respuesta anterior se descarta.
  int _sequence = 0;

  PhotoFilter? get selected => _selected;
  bool get rendering => _rendering;
  bool get loadingThumbnails => _loadingThumbnails;
  String? get error => _error;

  double strengthOf(PhotoFilter filter) =>
      _strengths[filter.code] ?? filter.defaultStrength;

  int paletteOf(PhotoFilter filter) => _palettes[filter.code] ?? 0;

  Map<String, dynamic> _parametersOf(PhotoFilter filter) =>
      filter.parameters(strengthOf(filter), palette: paletteOf(filter));

  Map<String, dynamic> get parameters =>
      _selected == null ? const {} : _parametersOf(_selected!);

  FilterPreview? get preview =>
      _selected == null ? null : _previews[_key(_selected!)];

  /// Imagen que debe verse: el resultado si existe, o la foto original.
  Uint8List get visibleImage => preview?.png ?? original;

  /// Identifica filtro y parámetros, para no procesar dos veces lo mismo.
  String? get selectionKey => _selected == null ? null : _key(_selected!);

  String _key(PhotoFilter filter) => '${filter.code}:${_parametersOf(filter)}';

  Future<void> loadThumbnails() async {
    if (_loadingThumbnails) return;
    _loadingThumbnails = true;
    _error = null;
    _notify();
    for (final filter in photoFilters) {
      if (_disposed) return;
      if (thumbnails.containsKey(filter.code) ||
          withoutFace.contains(filter.code)) {
        continue;
      }
      try {
        // Un rostro puede perderse en la miniatura: se busca en la foto completa.
        final result = await render(
          filter.needsFace ? original : thumbnail,
          filter.code,
          filter.parameters(filter.defaultStrength),
        );
        thumbnails[filter.code] = result.png;
        if (filter.needsFace) {
          _previews['${filter.code}:${filter.parameters(filter.defaultStrength)}'] =
              result;
        }
      } on ApiFailure catch (error) {
        if (error.code != _noFace) {
          _error = error.toString();
          break;
        }
        withoutFace.add(filter.code);
      } catch (error) {
        // Los demás fallarían por la misma causa; se ofrece reintentar.
        _error = error.toString();
        break;
      }
      _notify();
    }
    _loadingThumbnails = false;
    _notify();
  }

  Future<void> select(PhotoFilter? filter) async {
    _selected = filter;
    await _renderSelected();
  }

  Future<void> setStrength(double value) async {
    final filter = _selected;
    if (filter == null) return;
    _strengths[filter.code] = value;
    await _renderSelected();
  }

  /// Cambia los colores del duotono y vuelve a pedir la vista previa a la GPU.
  Future<void> setPalette(int index) async {
    final filter = _selected;
    if (filter == null || !filter.hasPalette) return;
    _palettes[filter.code] = index;
    await _renderSelected();
  }

  /// Mueve el control sin pedir aún la imagen (mientras se arrastra).
  void dragStrength(double value) {
    final filter = _selected;
    if (filter == null) return;
    _strengths[filter.code] = value;
    _notify();
  }

  Future<void> retry() async {
    await _renderSelected();
    if (_error == null) await loadThumbnails();
  }

  Future<void> _renderSelected() async {
    final ticket = ++_sequence;
    final filter = _selected;
    _error = null;
    if (filter == null || preview != null) {
      _rendering = false;
      _notify();
      return;
    }
    _rendering = true;
    _notify();
    final key = _key(filter);
    try {
      final result = await render(original, filter.code, parameters);
      _previews[key] = result;
    } catch (error) {
      if (ticket == _sequence) _error = error.toString();
    }
    if (ticket != _sequence) return;
    _rendering = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Miniatura cuadrada y centrada, para pedir a la GPU una imagen pequeña.
Future<Uint8List> squareThumbnail(Uint8List bytes, {int size = 220}) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final source = frame.image;
  final side = source.width < source.height ? source.width : source.height;
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    source,
    ui.Rect.fromLTWH(
      (source.width - side) / 2,
      (source.height - side) / 2,
      side.toDouble(),
      side.toDouble(),
    ),
    ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  source.dispose();
  image.dispose();
  picture.dispose();
  codec.dispose();
  return data!.buffer.asUint8List();
}
