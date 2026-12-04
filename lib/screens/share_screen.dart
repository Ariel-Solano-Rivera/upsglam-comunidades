import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../core/photo_filters.dart';
import '../core/upsglam_api.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'community_form.dart';

/// Último paso: descripción, comunidad y publicación.
class ShareScreen extends StatefulWidget {
  const ShareScreen({
    super.key,
    required this.filter,
    required this.preview,
    required this.original,
    required this.job,
    this.communityId,
  });

  final PhotoFilter filter;
  final FilterPreview preview;

  /// Foto elegida, antes del filtro, para compararla con el resultado.
  final Uint8List original;

  /// Procesamiento persistido.
  final ProcessingJob job;
  final String? communityId;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _caption = TextEditingController();
  List<Community> _communities = const [];
  String? _communityId;
  String? _joiningId;
  bool _loading = false;
  bool _publishing = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _communityId = widget.communityId;
    _loadCommunities();
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _loadCommunities() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await AppServices.instance.api.communities();
      if (!mounted) return;
      final loaded = rows.map(Community.fromApi).toList()
        ..sort((a, b) => a.isJoined == b.isJoined ? 0 : (a.isJoined ? -1 : 1));
      setState(() {
        _communities = loaded;
        final joined = loaded.where((item) => item.isJoined);
        if (!joined.any((item) => item.id == _communityId)) {
          _communityId = joined.isEmpty ? null : joined.first.id;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _join(Community community) async {
    if (_joiningId != null) return;
    setState(() => _joiningId = community.id);
    try {
      await AppServices.instance.api.joinCommunity(community.id);
      AppServices.instance.communitiesChanged();
      _communityId = community.id;
      await _loadCommunities();
    } catch (error) {
      _show(error.toString());
    } finally {
      if (mounted) setState(() => _joiningId = null);
    }
  }

  Future<void> _createCommunity() async {
    final created = await showCommunityForm(context);
    if (created == null || !mounted) return;
    _communityId = created.id;
    await _loadCommunities();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await AppServices.instance.api.saveResult(widget.job);
      _show('Resultado guardado en la galería (álbum UPSGlam).');
    } catch (error) {
      _show(error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publish() async {
    final communityId = _communityId;
    if (communityId == null || _publishing) return;
    setState(() => _publishing = true);
    final caption = _caption.text.trim();
    try {
      await AppServices.instance.api.createPost(
        communityId: communityId,
        processingRequestId: widget.job.requestId,
        caption: caption,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((route) => route.isFirst);
      AppServices.instance.feedRevision.value++;
      messenger.showSnackBar(
        const SnackBar(content: Text('Tu foto ya está publicada.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _publishing = false);
      _show(error.toString());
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
        centerTitle: true,
        title: const Text(
          'Compartir',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            key: const Key('save-result-button'),
            tooltip: 'Guardar en la galería',
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.download_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: _ComparedImage(
                    label: 'Original',
                    child: Image.memory(
                      widget.original,
                      fit: BoxFit.cover,
                      semanticLabel: 'Foto original',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ComparedImage(
                    label: 'Resultado GPU',
                    // El resultado persistido en Storage; mientras carga se ve la vista previa.
                    child: widget.job.resultUrl == null
                        ? Image.memory(widget.preview.png, fit: BoxFit.cover)
                        : Image.network(
                            widget.job.resultUrl!,
                            key: const Key('result-image'),
                            fit: BoxFit.cover,
                            semanticLabel:
                                'Resultado con filtro ${widget.filter.name}',
                            loadingBuilder: (context, child, progress) =>
                                progress == null
                                ? child
                                : Image.memory(
                                    widget.preview.png,
                                    fit: BoxFit.cover,
                                  ),
                            errorBuilder: (context, error, stack) =>
                                Image.memory(
                                  widget.preview.png,
                                  fit: BoxFit.cover,
                                ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('caption-field'),
                    controller: _caption,
                    maxLines: 4,
                    minLines: 3,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      hintText: 'Escribe una descripción…',
                      counterText: '',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _buildMetrics(),
          const Divider(height: 1),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Text(
              'Publicar en',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          ..._buildCommunities(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradientButton(
            key: const Key('publish-button'),
            label: _publishing ? 'Publicando…' : 'Compartir',
            onPressed: _publishing || _communityId == null ? null : _publish,
          ),
        ),
      ),
    );
  }

  /// Métricas medidas por la GPU; si no llegaron, no se muestra ningún número.
  Widget _buildMetrics() {
    final metrics = widget.job.metrics;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.memory_rounded, color: AppColors.gold),
      title: Text(
        '${widget.filter.name} · ${widget.job.statusLabel}',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        [
          ...gpuMetricLines(metrics),
          'Solicitud ${widget.job.requestId}',
        ].join('\n'),
      ),
      isThreeLine: true,
    );
  }

  List<Widget> _buildCommunities() {
    if (_loading && _communities.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) {
      return [
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'No se cargaron las comunidades',
          message: _error!,
        ),
        Center(
          child: TextButton(
            onPressed: _loadCommunities,
            child: const Text('Reintentar'),
          ),
        ),
      ];
    }
    return [
      ListTile(
        key: const Key('create-community-tile'),
        onTap: _createCommunity,
        leading: const CircleAvatar(
          backgroundColor: AppColors.goldSoft,
          child: Icon(Icons.add_rounded, color: AppColors.navy),
        ),
        title: const Text(
          'Crear un grupo nuevo',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
        subtitle: _communities.isEmpty
            ? const Text('Todavía no hay grupos: crea el primero.')
            : null,
      ),
      for (final community in _communities)
        ListTile(
          onTap: community.isJoined
              ? () => setState(() => _communityId = community.id)
              : null,
          leading: Avatar(url: community.avatarUrl, size: 40),
          title: Text(
            community.name,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          subtitle: Text(community.handle),
          trailing: community.isJoined
              ? Icon(
                  _communityId == community.id
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: _communityId == community.id
                      ? AppColors.gold
                      : AppColors.muted,
                )
              : TextButton(
                  onPressed: _joiningId == null ? () => _join(community) : null,
                  child: Text(
                    _joiningId == community.id ? 'Uniéndote…' : 'Unirme',
                  ),
                ),
        ),
    ];
  }
}

class _ComparedImage extends StatelessWidget {
  const _ComparedImage({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: AppColors.field, child: child),
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xCC061A3A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
