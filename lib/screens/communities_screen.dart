import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../widgets/common.dart';
import 'community_form.dart';

/// Grupos a los que ya pertenece la persona. Los demás se ven en Explorar.
class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({
    super.key,
    required this.onOpenCommunity,
    required this.onOpenDiscover,
  });

  final ValueChanged<Community> onOpenCommunity;
  final VoidCallback onOpenDiscover;

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends State<CommunitiesScreen> {
  List<Community> _communities = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppServices.instance.communitiesRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    AppServices.instance.communitiesRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = _communities.isEmpty);
    try {
      final rows = await AppServices.instance.api.communities();
      if (!mounted) return;
      setState(() {
        _communities = rows
            .map(Community.fromApi)
            .where((community) => community.isJoined)
            .toList();
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _leave(Community community) async {
    final confirmed = await confirmAction(
      context,
      title: 'Dejar de seguir',
      message: '¿Quieres dejar el grupo ${community.name}?',
      action: 'Dejar de seguir',
    );
    if (!confirmed) return;
    try {
      await AppServices.instance.api.leaveCommunity(community.id);
      AppServices.instance.communitiesChanged();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _createCommunity() async {
    final created = await showCommunityForm(context);
    if (created != null && mounted) widget.onOpenCommunity(created);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 70,
        title: Text(
          'Mis grupos',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('create-community-button'),
        onPressed: _createCommunity,
        icon: const Icon(Icons.group_add_outlined),
        label: const Text('Crear grupo'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 100),
          children: [
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_error != null) ...[
              EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'No se cargaron los grupos',
                message: _error!,
              ),
              Center(
                child: TextButton(
                  onPressed: _load,
                  child: const Text('Reintentar'),
                ),
              ),
            ] else if (_communities.isEmpty && !_loading) ...[
              const EmptyState(
                icon: Icons.groups_outlined,
                title: 'Aún no estás en ningún grupo',
                message: 'Crea el tuyo o únete a uno en Explorar.',
              ),
              Center(
                child: TextButton(
                  onPressed: widget.onOpenDiscover,
                  child: const Text('Ir a Explorar'),
                ),
              ),
            ],
            for (final community in _communities)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CommunityListTile(
                  community: community,
                  joined: true,
                  onTap: () => widget.onOpenCommunity(community),
                  onJoin: () => _leave(community),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
