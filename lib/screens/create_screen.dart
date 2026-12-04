import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../core/app_services.dart';
import '../core/filter_editor.dart';
import '../theme/app_theme.dart';
import 'filter_screen.dart';

/// Primer paso para publicar: elegir una foto de la galería o tomarla.
class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key, this.communityId});

  /// Grupo preseleccionado al publicar desde su pantalla.
  final String? communityId;

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  static const _maxBytes = 10 * 1024 * 1024;

  /// La vista previa y el resultado definitivo usan esta misma resolución, así
  /// que las convoluciones se ven igual antes y después de publicar.
  static const _maxSide = 1080.0;

  final _picker = ImagePicker();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _recoverLostPhoto();
  }

  /// Android puede cerrar la app mientras la cámara está abierta.
  Future<void> _recoverLostPhoto() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final lost = await _picker.retrieveLostData();
      final files = lost.files;
      if (files != null && files.isNotEmpty) await _open(files.first);
    } on MissingPluginException {
      // Sin plataforma nativa (pruebas de widgets) no hay foto que recuperar.
    } on PlatformException {
      // No hay nada pendiente: la persona puede elegir otra foto.
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_loading) return;
    try {
      final photo = await _picker.pickImage(
        source: source,
        maxWidth: _maxSide,
        maxHeight: _maxSide,
        imageQuality: 92,
      );
      if (photo != null) await _open(photo);
    } on PlatformException catch (error) {
      _show(
        source == ImageSource.camera
            ? 'No se pudo abrir la cámara (${error.code}).'
            : 'No se pudo abrir la galería (${error.code}).',
      );
    }
  }

  Future<void> _open(XFile photo) async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final bytes = await photo.readAsBytes();
      if (bytes.length > _maxBytes) {
        _show('La imagen supera el límite de 10 MB.');
        return;
      }
      final thumbnail = await squareThumbnail(bytes);
      if (!mounted) return;
      final editor = FilterEditor(
        original: bytes,
        thumbnail: thumbnail,
        render: (image, filter, parameters) => AppServices.instance.api.preview(
          image: image,
          filter: filter,
          parameters: parameters,
        ),
      );
      setState(() => _loading = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FilterScreen(
            editor: editor,
            photoPath: photo.path,
            communityId: widget.communityId,
          ),
        ),
      );
    } catch (_) {
      _show('No se pudo leer la imagen. Usa un archivo JPG, PNG o WEBP.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close_rounded, size: 28),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: const Text(
          'Nueva publicación',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: 'Elegir una foto de la galería',
                child: InkWell(
                  onTap: () => _pick(ImageSource.gallery),
                  child: Center(
                    child: _loading
                        ? const CircularProgressIndicator()
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 112,
                                  height: 112,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.gold,
                                      width: 3,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 52,
                                    color: AppColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 22),
                                Text(
                                  'Elige una foto',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'JPG, PNG o WEBP de hasta 10 MB',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _loading
                          ? null
                          : () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galería'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _loading
                          ? null
                          : () => _pick(ImageSource.camera),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 54),
                      ),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Cámara'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
