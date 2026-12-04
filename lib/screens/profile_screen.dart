import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../core/photo_filters.dart';
import '../core/upsglam_api.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';
import '../widgets/photo_picker.dart';
import 'post_screen.dart';
import 'user_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  Map<String, dynamic>? _profile;
  List<ProcessingJob> _history = [];
  List<CommunityPost> _posts = [];
  List<Community> _communities = const [];
  UserStats _stats = const UserStats();
  String _historyFilter = 'all';

  /// Solicitudes con un reintento en curso: evita crear dos por doble toque.
  final Set<String> _retrying = {};

  List<ProcessingJob> get _visibleHistory => _history.where((job) {
    if (_historyFilter == 'all') return true;
    if (_historyFilter == 'errors') {
      return job.status == 'failed' || job.status == 'rejected';
    }
    if (_historyFilter == 'pending') return !job.terminal;
    return job.status == _historyFilter;
  }).toList();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    AppServices.instance.communitiesRevision.addListener(_load);
    AppServices.instance.feedRevision.addListener(_load);
    _load();
  }

  Future<void> _load() async {
    final userId = AppServices.instance.currentUserId;
    if (userId == null || !mounted) return;
    try {
      final api = AppServices.instance.api;
      final values = await Future.wait<Object>([
        api.me(),
        api.history(),
        api.communities(),
        api.userPosts(userId),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = values[0] as Map<String, dynamic>;
        _history = (values[1] as List<Map<String, dynamic>>)
            .map(ProcessingJob.fromJson)
            .toList();
        _communities = (values[2] as List<Map<String, dynamic>>)
            .map(Community.fromApi)
            .toList();
        _posts = (values[3] as List<Map<String, dynamic>>)
            .map(CommunityPost.fromApi)
            .toList();
      });
      await _loadStats(userId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _loadStats(String userId) async {
    try {
      final stats = UserStats.fromApi(
        await AppServices.instance.api.userStats(userId),
      );
      if (mounted) setState(() => _stats = stats);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _retry(ProcessingJob job) async {
    if (!_retrying.add(job.requestId)) return;
    setState(() {});
    try {
      final replacement = await AppServices.instance.api.retryProcessing(
        job.requestId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reintento creado: ${replacement.requestId}')),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      _retrying.remove(job.requestId);
      if (mounted) setState(() {});
    }
  }

  void _showJob(ProcessingJob job) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _JobDetail(
        job: job,
        onRetry: job.status == 'failed' || job.status == 'rejected'
            ? () {
                Navigator.pop(sheetContext);
                _retry(job);
              }
            : null,
      ),
    );
  }

  void _showHistoryFilter() {
    const options = {
      'all': 'Todos',
      'succeeded': 'Completados',
      'pending': 'En cola o en proceso',
      'errors': 'Fallidos/rechazados',
    };
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options.entries)
              RadioListTile<String>(
                value: option.key,
                groupValue: _historyFilter,
                title: Text(option.value),
                onChanged: (value) {
                  if (value != null) setState(() => _historyFilter = value);
                  Navigator.pop(sheetContext);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    AppServices.instance.communitiesRevision.removeListener(_load);
    AppServices.instance.feedRevision.removeListener(_load);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '@${_profile?['username'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
            Text(
              'Perfil',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 10),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar perfil e historial',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            onPressed: () => _showSettings(context),
            icon: const Icon(Icons.menu_rounded, size: 28),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(child: _buildProfileHeader(context)),
          SliverPersistentHeader(
            pinned: true,
            delegate: _ProfileTabDelegate(
              TabBar(
                controller: _tabController,
                indicatorColor: AppColors.navy,
                labelColor: AppColors.ink,
                unselectedLabelColor: AppColors.muted,
                indicatorSize: TabBarIndicatorSize.label,
                tabs: const [
                  Tab(icon: Icon(Icons.grid_on_rounded)),
                  Tab(icon: Icon(Icons.auto_awesome_rounded)),
                ],
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [_buildPostGrid(), _buildHistory(context)],
        ),
      ),
    );
  }

  Widget _buildPhoto() => Semantics(
    button: true,
    label: 'Cambiar foto de perfil',
    child: GestureDetector(
      onTap: _changePhoto,
      child: Stack(
        children: [
          PersonAvatar(
            name: _profile?['display_name'] as String? ?? '',
            url: _profile?['avatar_url'] as String? ?? '',
            size: 88,
          ),
          const Positioned(
            right: 0,
            bottom: 0,
            child: CircleAvatar(
              radius: 14,
              backgroundColor: AppColors.gold,
              child: Icon(
                Icons.photo_camera_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _changePhoto() async {
    final api = AppServices.instance.api;
    final current = _profile?['avatar_url'] as String? ?? '';
    final changed = await changePhoto(
      context,
      title: 'Foto de perfil',
      maxSide: 800,
      onPicked: (path) async {
        await api.setAvatar(path);
      },
      onRemove: current.isEmpty
          ? null
          : () async {
              await api.removeAvatar();
            },
    );
    if (changed) await _load();
  }

  Widget _buildProfileHeader(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildPhoto(),
              const SizedBox(width: 22),
              Expanded(
                child: _ProfileStat(
                  value: '${_posts.length}',
                  label: 'publicaciones',
                ),
              ),
              Expanded(
                child: _ProfileStat(
                  value: '${_stats.followers}',
                  label: 'seguidores',
                ),
              ),
              Expanded(
                child: _ProfileStat(
                  value: '${_stats.following}',
                  label: 'siguiendo',
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Text(
            _profile?['display_name'] as String? ?? '',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          const SizedBox(height: 3),
          Text(
            '@${_profile?['username'] ?? ''}',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 9),
          Text(
            _profile?['bio'] as String? ?? '',
            style: TextStyle(fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _showEditProfile(context),
                  child: const Text('Editar perfil'),
                ),
              ),
              const SizedBox(width: 9),
              IconButton.outlined(
                tooltip: 'Buscar personas',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (pageContext) => PeopleSearchScreen(
                      title: 'Buscar personas',
                      onTap: (person) => openUser(pageContext, person.id),
                    ),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Mis grupos (${_communities.where((item) => item.isJoined).length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _communities
                  .where((community) => community.isJoined)
                  .length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final community = _communities
                    .where((community) => community.isJoined)
                    .toList()[index];
                // El nombre completo queda en el Tooltip si no cabe debajo.
                return Tooltip(
                  message: community.name,
                  child: SizedBox(
                    width: 70,
                    child: Column(
                      children: [
                        Avatar(
                          url: community.avatarUrl,
                          size: 56,
                          ring: true,
                          ringColors: AppColors.ringColors,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          community.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostGrid() {
    if (_posts.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          icon: Icons.grid_off_rounded,
          title: 'Aún no publicas',
          message: 'Tus fotos publicadas en grupos aparecerán aquí.',
        ),
      );
    }
    return PostGrid(posts: _posts, communities: _communities, onChanged: _load);
  }

  Widget _buildHistory(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Historial de procesamiento',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            TextButton.icon(
              onPressed: _showHistoryFilter,
              icon: const Icon(Icons.filter_list_rounded, size: 18),
              label: const Text('Filtrar'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_history.isEmpty)
          const EmptyState(
            icon: Icons.history_rounded,
            title: 'Sin procesamientos',
            message: 'Tus solicitudes aparecerán aquí.',
          ),
        if (_history.isNotEmpty && _visibleHistory.isEmpty)
          const EmptyState(
            icon: Icons.filter_alt_off_rounded,
            title: 'Sin resultados para este filtro',
            message: 'Selecciona otro estado del historial.',
          ),
        for (final item in _visibleHistory)
          _RealHistoryCard(
            job: item,
            retrying: _retrying.contains(item.requestId),
            onTap: () => _showJob(item),
            onRetry: () => _retry(item),
          ),
      ],
    );
  }

  void _showSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
                child: Text(
                  'Configuración',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    _SettingsTile(
                      icon: Icons.person_outline_rounded,
                      title: 'Cuenta',
                      subtitle: 'Nombre, usuario y biografía',
                      onTap: () => _showEditProfile(context),
                    ),
                    _SettingsTile(
                      icon: Icons.dns_outlined,
                      title: 'Conexión con la API',
                      subtitle: AppServices.instance.apiUrl,
                      onTap: () => _showApiSettings(context),
                    ),
                    const Divider(),
                    _SettingsTile(
                      icon: Icons.logout_rounded,
                      title: 'Cerrar sesión',
                      subtitle: 'Volver a la pantalla de acceso',
                      danger: true,
                      onTap: () {
                        Navigator.pop(context);
                        widget.onSignOut();
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'UPSGlam Comunidades',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showApiSettings(BuildContext parentContext) {
    final controller = TextEditingController(text: AppServices.instance.apiUrl);
    showDialog<void>(
      context: parentContext,
      builder: (context) => AlertDialog(
        title: const Text('URL de la API'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Configura la dirección del backend WebFlux según el entorno de ejecución.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.link_rounded),
                labelText: 'URL base',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Para un dispositivo físico usa la IP local del servidor, no localhost.',
              style: TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await AppServices.instance.setApiUrl(controller.text);
                if (!context.mounted) return;
                Navigator.pop(context);
                if (mounted) setState(() {});
              } on FormatException catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(error.message)));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  void _showEditProfile(BuildContext context) {
    final nameController = TextEditingController(
      text: _profile?['display_name'] as String? ?? '',
    );
    final usernameController = TextEditingController(
      text: _profile?['username'] as String? ?? '',
    );
    final bioController = TextEditingController(
      text: _profile?['bio'] as String? ?? '',
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Editar perfil',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 20),
                Center(
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _changePhoto();
                    },
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Cambiar foto de perfil'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  controller: nameController,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: usernameController,
                  decoration: const InputDecoration(labelText: 'Usuario'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bioController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'Biografía',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(
                    label: 'Guardar cambios',
                    onPressed: () async {
                      try {
                        final profile = await AppServices.instance.api.updateMe(
                          displayName: nameController.text.trim(),
                          username: usernameController.text.trim(),
                          bio: bioController.text.trim(),
                        );
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        if (mounted) setState(() => _profile = profile);
                      } catch (error) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(error.toString())),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      usernameController.dispose();
      bioController.dispose();
    });
  }
}

class _RealHistoryCard extends StatelessWidget {
  const _RealHistoryCard({
    required this.job,
    required this.retrying,
    required this.onTap,
    required this.onRetry,
  });
  final ProcessingJob job;
  final bool retrying;
  final VoidCallback onTap;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final succeeded = job.status == 'succeeded';
    final gpuTime = job.metrics?['gpu_time_ms'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: RemoteImage(
                    url: job.resultUrl ?? job.originalUrl ?? '',
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        photoFilterName(job.filter),
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        job.requestId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(fontSize: 10),
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: succeeded
                                  ? const Color(0x1427C499)
                                  : const Color(0x14E5484D),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              job.statusLabel,
                              style: TextStyle(
                                color: succeeded
                                    ? const Color(0xFF168B6E)
                                    : Theme.of(context).colorScheme.error,
                                fontWeight: FontWeight.w800,
                                fontSize: 9,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (gpuTime != null) ...[
                            const Icon(
                              Icons.bolt_rounded,
                              color: AppColors.gold,
                              size: 15,
                            ),
                            Text(
                              '${(gpuTime as num).toStringAsFixed(3)} ms',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                              ),
                            ),
                          ],
                          if (job.status == 'failed' ||
                              job.status == 'rejected') ...[
                            IconButton(
                              tooltip: 'Reintentar como nueva solicitud',
                              visualDensity: VisualDensity.compact,
                              onPressed: retrying ? null : onRetry,
                              icon: retrying
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh_rounded, size: 19),
                            ),
                          ],
                        ],
                      ),
                      if (job.errorMessage != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          job.errorMessage!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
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

/// Detalle de una solicitud: original, resultado, estado, métricas y acciones.
class _JobDetail extends StatefulWidget {
  const _JobDetail({required this.job, this.onRetry});

  final ProcessingJob job;
  final VoidCallback? onRetry;

  @override
  State<_JobDetail> createState() => _JobDetailState();
}

class _JobDetailState extends State<_JobDetail> {
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppServices.instance.api.saveResult(widget.job);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Guardado en la galería (álbum UPSGlam).'),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _image(String label, String? url) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        AspectRatio(
          aspectRatio: 1,
          child: RemoteImage(
            url: url ?? '',
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${photoFilterName(job.filter)} · ${job.statusLabel}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            SelectableText(
              job.requestId,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _image('Original', job.originalUrl),
                const SizedBox(width: 10),
                _image('Resultado', job.resultUrl),
              ],
            ),
            const SizedBox(height: 14),
            for (final line in gpuMetricLines(job.metrics))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line),
              ),
            if (job.errorMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                '${job.errorCode ?? 'ERROR'}: ${job.errorMessage}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (job.status == 'succeeded')
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.download_rounded),
                      label: Text(
                        _saving ? 'Guardando…' : 'Guardar en galería',
                      ),
                    ),
                  ),
                if (widget.onRetry != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reintentar'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, fontSize: 9),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Theme.of(context).colorScheme.error : AppColors.ink;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w800, color: color),
      ),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class _ProfileTabDelegate extends SliverPersistentHeaderDelegate {
  _ProfileTabDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Container(color: Colors.white, child: tabBar);

  @override
  bool shouldRebuild(covariant _ProfileTabDelegate oldDelegate) => false;
}
