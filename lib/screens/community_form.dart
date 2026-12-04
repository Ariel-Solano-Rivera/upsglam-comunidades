import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Crea un grupo, o edita [existing]. Devuelve el grupo guardado o `null`.
///
/// No hay revisión previa: quien lo crea queda como dueño de inmediato.
Future<Community?> showCommunityForm(
  BuildContext context, {
  Community? existing,
}) {
  return showModalBottomSheet<Community>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CommunityForm(existing: existing),
  );
}

class _CommunityForm extends StatefulWidget {
  const _CommunityForm({this.existing});

  final Community? existing;

  @override
  State<_CommunityForm> createState() => _CommunityFormState();
}

class _CommunityFormState extends State<_CommunityForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late String _category = widget.existing?.category ?? communityCategories.last;
  late bool _private = widget.existing?.isPrivate ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = AppServices.instance.api;
      final visibility = _private ? 'private' : 'public';
      final existing = widget.existing;
      final row = existing == null
          ? await api.createCommunity(
              name: _name.text.trim(),
              description: _description.text.trim(),
              category: _category,
              visibility: visibility,
            )
          : await api.updateCommunity(
              existing.id,
              name: _name.text.trim(),
              description: _description.text.trim(),
              category: _category,
              visibility: visibility,
            );
      AppServices.instance.communitiesChanged();
      if (mounted) Navigator.pop(context, Community.fromApi(row));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.existing == null;
    final categories = {...communityCategories, _category}.toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  creating ? 'Crear grupo' : 'Editar grupo',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (creating) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Se crea al instante y tú lo administras.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 22),
                TextFormField(
                  key: const Key('community-name-field'),
                  controller: _name,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    counterText: '',
                    prefixIcon: Icon(Icons.groups_outlined),
                  ),
                  validator: (value) => (value ?? '').trim().length < 3
                      ? 'Escribe al menos 3 letras.'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                    labelText: 'Categoría',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: [
                    for (final category in categories)
                      DropdownMenuItem(value: category, child: Text(category)),
                  ],
                  onChanged: (value) =>
                      setState(() => _category = value ?? _category),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descripción (opcional)',
                    counterText: '',
                    alignLabelWithHint: true,
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _private,
                  onChanged: (value) => setState(() => _private = value),
                  title: const Text(
                    'Grupo privado',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    _private
                        ? 'Solo lo ve la gente que agregues.'
                        : 'Cualquiera puede verlo y unirse.',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(
                    key: const Key('community-save-button'),
                    label: _saving
                        ? 'Guardando…'
                        : (creating ? 'Crear grupo' : 'Guardar cambios'),
                    onPressed: _saving ? null : _save,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
