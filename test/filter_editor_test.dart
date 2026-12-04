import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsglam/core/filter_editor.dart';
import 'package:upsglam/core/photo_filters.dart';
import 'package:upsglam/core/upsglam_api.dart';
import 'package:upsglam/screens/filter_screen.dart';
import 'package:upsglam/theme/app_theme.dart';

final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

PhotoFilter _filter(String code) =>
    photoFilters.firstWhere((filter) => filter.code == code);

FilterEditor _editor(RenderPreview render) =>
    FilterEditor(original: _pixel, thumbnail: _pixel, render: render);

void main() {
  test('los parámetros respetan los rangos que acepta cada kernel', () {
    expect(_filter('mean').parameters(0.2), {'radius': 1});
    expect(_filter('mean').parameters(1), {'radius': 2});
    expect(_filter('sharpen').parameters(1), {'intensity': 2});
    expect(_filter('ups_prism').parameters(1), {'intensity': 1});
    expect(_filter('duotone').parameters(0.5)['intensity'], 0.5);
    expect(photoFilters.length, 7);
  });

  test('el duotono envía colores #RRGGBB de la paleta elegida', () {
    final hex = RegExp(r'^#[0-9A-Fa-f]{6}$');
    for (var i = 0; i < duotonePalettes.length; i++) {
      final parameters = _filter('duotone').parameters(1, palette: i);
      expect(parameters['lowColor'], matches(hex));
      expect(parameters['highColor'], matches(hex));
      expect(parameters['lowColor'], duotonePalettes[i].low);
    }
    // Los demás filtros ignoran la paleta.
    expect(_filter('ups_prism').parameters(1, palette: 2), {'intensity': 1});
  });

  test('cambiar la paleta pide otra vista previa con esos colores', () async {
    final calls = <Map<String, dynamic>>[];
    final editor = _editor((image, filter, parameters) async {
      calls.add(parameters);
      return FilterPreview(png: Uint8List.fromList([calls.length]));
    });
    await editor.select(_filter('duotone'));
    final firstKey = editor.selectionKey;
    await editor.setPalette(2);
    expect(editor.paletteOf(_filter('duotone')), 2);
    expect(calls.last['lowColor'], duotonePalettes[2].low);
    expect(editor.selectionKey, isNot(firstKey));
    editor.dispose();
  });

  test('los estados del trabajo y las métricas se muestran legibles', () {
    expect(processingStatusLabel('queued'), 'En cola de la GPU');
    expect(processingStatusLabel('processing'), 'Ejecutando en la GPU');
    expect(gpuMetricLines(null), ['Métricas GPU no disponibles']);
    final lines = gpuMetricLines({
      'width': 17,
      'height': 5,
      'block_x': 16,
      'block_y': 16,
      'block_z': 1,
      'grid_x': 2,
      'grid_y': 1,
      'grid_z': 1,
      'threads_launched': 512,
      'gpu_time_ms': 0.0123,
    });
    expect(lines.first, contains('bloque 16×16×1 · grid 2×1×1'));
    expect(lines.last, contains('512 hilos'));
    expect(lines.last, contains('0.012 ms de kernel GPU'));
  });

  test('descarta la respuesta de un filtro que ya no está elegido', () async {
    final pending = <String, Completer<FilterPreview>>{};
    final editor = _editor(
      (_, filter, _) => (pending[filter] = Completer<FilterPreview>()).future,
    );

    final first = editor.select(_filter('thermal'));
    final second = editor.select(_filter('duotone'));
    pending['duotone']!.complete(FilterPreview(png: Uint8List.fromList([2])));
    await second;
    pending['thermal']!.completeError(const ApiFailure('X', 'tarde'));
    await first;

    expect(editor.visibleImage, [2]);
    expect(editor.error, isNull);
    expect(editor.rendering, isFalse);
  });

  test('si la GPU falla conserva el original y permite reintentar', () async {
    var available = false;
    final editor = _editor((_, _, _) async {
      if (!available) throw const ApiFailure('GPU_UNAVAILABLE', 'Sin GPU');
      return FilterPreview(png: Uint8List.fromList([7]));
    });

    await editor.select(_filter('mean'));
    expect(editor.error, 'Sin GPU');
    expect(editor.preview, isNull);
    expect(editor.visibleImage, same(_pixel));

    available = true;
    await editor.retry();
    expect(editor.error, isNull);
    expect(editor.visibleImage, [7]);
    expect(editor.thumbnails.length, photoFilters.length);
  });

  test('una foto sin rostro no impide usar los demás filtros', () async {
    final editor = _editor((_, filter, _) async {
      if (filter == 'valdok') {
        throw const ApiFailure('NO_FACE_DETECTED', 'Sin rostro');
      }
      return FilterPreview(png: _pixel);
    });

    await editor.loadThumbnails();
    expect(editor.error, isNull);
    expect(editor.withoutFace, {'valdok'});
    expect(editor.thumbnails.length, photoFilters.length - 1);

    await editor.select(_filter('valdok'));
    expect(editor.error, 'Sin rostro');
    expect(editor.preview, isNull);
  });

  test('no vuelve a pedir una combinación ya procesada', () async {
    var calls = 0;
    final editor = _editor((_, _, _) async {
      calls++;
      return FilterPreview(png: _pixel);
    });

    await editor.select(_filter('ups_prism'));
    await editor.select(null);
    await editor.select(_filter('ups_prism'));
    expect(calls, 1);

    await editor.setStrength(0.3);
    expect(calls, 2);
  });

  testWidgets('elige filtro y ajusta su intensidad', (tester) async {
    final requested = <String>[];
    final editor = _editor((_, filter, _) async {
      requested.add(filter);
      return FilterPreview(png: _pixel, gpuTimeMs: 1.25, threads: 256);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    FilterScreen(editor: editor, photoPath: 'foto.png'),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(requested.toSet(), photoFilters.map((item) => item.code).toSet());

    TextButton next() =>
        tester.widget<TextButton>(find.byKey(const Key('next-button')));
    expect(next().onPressed, isNull, reason: 'sin filtro no se puede seguir');

    final tile = find.byKey(const Key('filter-ups_prism'));
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(next().onPressed, isNotNull);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('strength-slider')), findsOneWidget);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();

    expect(next().onPressed, isNotNull);
  });
}
