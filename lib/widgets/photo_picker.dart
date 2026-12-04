import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Ofrece galería, cámara y, si ya hay una foto, quitarla.
///
/// [onPicked] recibe la ruta elegida; [onRemove] en `null` oculta esa opción.
/// Devuelve `true` si algo cambió.
Future<bool> changePhoto(
  BuildContext context, {
  required String title,
  required Future<void> Function(String path) onPicked,
  Future<void> Function()? onRemove,
  double maxSide = 1080,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final action = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: Text(
              title,
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(sheetContext, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tomar una foto'),
            onTap: () => Navigator.pop(sheetContext, 'camera'),
          ),
          if (onRemove != null)
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: Text(
                'Quitar foto',
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
              onTap: () => Navigator.pop(sheetContext, 'remove'),
            ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
  if (action == null) return false;
  try {
    if (action == 'remove') {
      await onRemove?.call();
      return true;
    }
    final photo = await ImagePicker().pickImage(
      source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: maxSide,
      maxHeight: maxSide,
      imageQuality: 88,
    );
    if (photo == null) return false;
    messenger.showSnackBar(const SnackBar(content: Text('Subiendo la foto…')));
    await onPicked(photo.path);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Foto actualizada.')));
    return true;
  } on PlatformException catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('No se pudo abrir la foto (${error.code}).')),
    );
  } catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.toString())));
  }
  return false;
}
