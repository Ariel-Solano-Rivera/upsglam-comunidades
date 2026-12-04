import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';
import '../widgets/photo_picker.dart';
import 'community_form.dart';
import 'conversations_screen.dart';
import 'create_screen.dart';
import 'post_screen.dart';
import 'user_screen.dart';

class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({super.key, required this.community});

  final Community community;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen>
    with SingleTickerProviderStateMixin {
  late Community _community = widget.community;
  late bool _joined;
  late final TabController _tabController;
  List<CommunityPost> _posts = [];
  List<Person> _members = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _joined = widget.community.isJoined;
    _tabController = TabController(length: 3, vsync: this);
    _load();
  }

  Future<void> _load() async {
    try {
      final api = AppServices.instance.api;
      final values = await Future.wait<Object>([
        api.community(_community.id),
        api.communityPosts(_community.id),
        api.members(_community.id),
      ]);
      if (!mounted) return;
      setState(() {
        _community = Community.fromApi(values[0] as Map<String, dynamic>);
        _joined = _community.isJoined;
        _posts = (values[1] as List<Map<String, dynamic>>)
            .map(CommunityPost.fromApi)
            .toList();
        _members = (values[2] as List<Map<String, dynamic>>)
            .map(Person.fromApi)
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

  /// Ejecuta un cambio en el servidor y vuelve a consultar el grupo.
  Future<void> _change(Future<void> Function() action) async {
    try {
      await action();
      AppServices.instance.communitiesChanged();
      await _load();
    } catch (error) {
      _show(error.toString());
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _toggleMembership() async {
    final api = AppServices.instance.api;
    if (!_joined) {
      await _change(() => api.joinCommunity(_community.id));
      return;
    }
    if (!await _confirm(
      'Dejar de seguir',
      '¿Quieres dejar el grupo ${_community.name}?',
      'Dejar de seguir',
    )) {
      return;
    }
    try {
      await api.leaveCommunity(_community.id);
      AppServices.instance.communitiesChanged();
      // Al salir de un grupo privado deja de ser visible.
      if (_community.isPrivate) {
        if (mounted) Navigator.pop(context);
      } else {
        await _load();
      }
    } catch (error) {
      _show(error.toString());
    }
  }

  Future<void> _edit() async {
    final updated = await showCommunityForm(context, existing: _community);
    if (updated != null && mounted) setState(() => _community = updated);
  }

  Future<void> _delete() async {
    if (!await _confirm(
      'Eliminar grupo',
      'Se borrarán ${_community.name} y todas sus publicaciones. No se puede deshacer.',
      'Eliminar',
    )) {
      return;
    }
    try {
      await AppServices.instance.api.deleteCommunity(_community.id);
      AppServices.instance.communitiesChanged();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      _show(error.toString());
    }
  }

  void _invitePeople() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (pageContext) => PeopleSearchScreen(
          title: 'Invitar personas',
          actionLabel: 'Invitar',
          excludedIds: {for (final member in _members) member.id},
          onTap: (person) {
            Navigator.pop(pageContext);
            _change(() async {
              await AppServices.instance.api.inviteMember(
                _community.id,
                person.id,
              );
              _show('Invitación enviada a ${person.displayName}.');
            });
          },
        ),
      ),
    );
  }

  /// [kind] es `avatar` o `cover`.
  Future<void> _changePhoto(String kind) async {
    final api = AppServices.instance.api;
    final cover = kind == 'cover';
    final current = cover ? _community.coverUrl : _community.avatarUrl;
    final changed = await changePhoto(
      context,
      title: cover ? 'Portada del grupo' : 'Foto del grupo',
      maxSide: cover ? 1600 : 800,
      onPicked: (path) async {
        await api.setCommunityPhoto(_community.id, kind, path);
      },
      onRemove: current.isEmpty
          ? null
          : () async {
              await api.removeCommunityPhoto(_community.id, kind);
            },
    );
    if (!changed) return;
    AppServices.instance.communitiesChanged();
    if (mounted) await _load();
  }

  Future<void> _publish() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CreateScreen(communityId: _community.id),
      ),
    );
    if (mounted) await _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final community = _community;
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            // La portada más la franja blanca donde sobresale la foto del grupo.
            expandedHeight: _coverHeight + _avatarOverhang,
            pinned: true,
            foregroundColor: Colors.white,
            backgroundColor: community.accent,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton.filled(
                onPressed: () => Navigator.pop(context),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x66000000),
                ),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            ),
            actions: [
              IconButton.filled(
                onPressed: () => _showOptions(context),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x66000000),
                ),
                icon: const Icon(Icons.more_horiz_rounded),
              ),
              const SizedBox(width: 8),
            ],
            // La foto del grupo va dentro del mismo fondo que la portada para
            // pintarse encima de ella. Desde otro sliver quedaba debajo, porque la
            // barra fija se pinta sobre el contenido que la sigue.
            flexibleSpace: FlexibleSpaceBar(
              background: ColoredBox(
                color: Colors.white,
                child: Stack(
                  children: [
                    Positioned.fill(
                      bottom: _avatarOverhang,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RemoteImage(url: community.coverUrl),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x40000000), Color(0x14000000)],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 20,
                      bottom: 0,
                      child: _buildGroupPhoto(community),
                    ),
                    Positioned(
                      right: 20,
                      bottom: 4,
                      child: _buildHeaderActions(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(child: _buildHeader(context)),
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabHeaderDelegate(
              TabBar(
                controller: _tabController,
                indicatorColor: AppColors.navy,
                indicatorSize: TabBarIndicatorSize.label,
                labelColor: AppColors.ink,
                unselectedLabelColor: AppColors.muted,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                tabs: [
                  const Tab(
                    icon: Icon(Icons.grid_on_rounded),
                    text: 'Publicaciones',
                  ),
                  const Tab(
                    icon: Icon(Icons.people_outline_rounded),
                    text: 'Miembros',
                  ),
                  const Tab(
                    icon: Icon(Icons.info_outline_rounded),
                    text: 'Acerca de',
                  ),
                ],
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildPosts(),
            _buildMembers(context),
            _buildAbout(context),
          ],
        ),
      ),
      floatingActionButton: _joined
          ? FloatingActionButton.extended(
              onPressed: _publish,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Publicar'),
            )
          : null,
    );
  }

  /// Alto de la portada y cuánto baja la foto del grupo por debajo de ella.
  static const _coverHeight = 190.0;
  static const _avatarOverhang = 50.0;

  Widget _buildGroupPhoto(Community community) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 5),
      boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 18)],
    ),
    child: GestureDetector(
      onTap: community.canManage ? () => _changePhoto('avatar') : null,
      child: Avatar(url: community.avatarUrl, size: 88),
    ),
  );

  Widget _buildHeaderActions(BuildContext context) {
    final community = _community;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_joined) ...[
          IconButton.outlined(
            tooltip: 'Conversación del grupo',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    ChatScreen(communityId: community.id, name: community.name),
              ),
            ),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
          ),
          const SizedBox(width: 9),
        ],
        SizedBox(
          height: 40,
          child: community.canManage
              ? OutlinedButton.icon(
                  onPressed: () => _showOptions(context),
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Administrar'),
                )
              : _joined
              ? OutlinedButton.icon(
                  onPressed: _toggleMembership,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Dejar de seguir'),
                )
              : FilledButton.icon(
                  onPressed: _toggleMembership,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Unirme'),
                ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final community = _community;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  community.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (community.isVerified) ...[
                const SizedBox(width: 6),
                const VerifiedBadge(size: 20),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(community.handle, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 13),
          Text(
            community.description,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _Stat(
                value: _compactNumber(community.members),
                label: 'miembros',
              ),
              const SizedBox(width: 28),
              _Stat(value: '${community.posts}', label: 'publicaciones'),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: community.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  community.category,
                  style: TextStyle(
                    color: community.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPosts() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_posts.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.photo_library_outlined,
          title: _error == null ? 'Sin publicaciones' : 'No se pudo cargar',
          message:
              _error ??
              (_joined
                  ? 'Publica la primera foto con el botón de abajo.'
                  : 'Únete para publicar la primera foto.'),
        ),
      );
    }
    return PostGrid(posts: _posts, communities: [_community], onChanged: _load);
  }

  static const _roleLabels = {
    'owner': 'Creó el grupo',
    'admin': 'Administra',
    'member': 'Miembro',
  };

  Widget _buildMembers(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 100),
      children: [
        if (_error != null)
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'No se pudo cargar el grupo',
            message: _error!,
          ),
        if (_community.canManage)
          ListTile(
            key: const Key('add-people-tile'),
            onTap: _invitePeople,
            leading: const CircleAvatar(
              backgroundColor: AppColors.goldSoft,
              child: Icon(
                Icons.person_add_alt_1_rounded,
                color: AppColors.navy,
              ),
            ),
            title: const Text(
              'Invitar personas',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        for (final member in _members)
          ListTile(
            onTap: () => openUser(context, member.id),
            leading: PersonAvatar(
              name: member.displayName,
              url: member.avatarUrl,
            ),
            title: Text(
              member.displayName,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '@${member.username} · ${member.isPending ? 'Invitación enviada' : _roleLabels[member.role] ?? member.role}',
            ),
            trailing: _memberMenu(member),
          ),
      ],
    );
  }

  /// Solo muestra las acciones que el servidor permitiría.
  Widget? _memberMenu(Person member) {
    if (member.role == 'owner' ||
        member.id == AppServices.instance.currentUserId) {
      return null;
    }
    final canRemove =
        _community.isOwner || (_community.canManage && member.role == 'member');
    if (!canRemove) return null;
    final api = AppServices.instance.api;
    if (member.isPending) {
      return TextButton(
        onPressed: () =>
            _change(() => api.removeMember(_community.id, member.id)),
        child: const Text('Cancelar'),
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'Administrar miembro',
      onSelected: (action) async {
        if (action == 'remove') {
          if (!await _confirm(
            'Quitar del grupo',
            '¿Quitar a ${member.displayName} de ${_community.name}?',
            'Quitar',
          )) {
            return;
          }
          await _change(() => api.removeMember(_community.id, member.id));
        } else {
          await _change(
            () => api.setMemberRole(_community.id, member.id, action),
          );
        }
      },
      itemBuilder: (_) => [
        if (_community.isOwner && member.role == 'member')
          const PopupMenuItem(
            value: 'admin',
            child: Text('Dar permiso para administrar'),
          ),
        if (_community.isOwner && member.role == 'admin')
          const PopupMenuItem(
            value: 'member',
            child: Text('Quitar permiso para administrar'),
          ),
        const PopupMenuItem(value: 'remove', child: Text('Quitar del grupo')),
      ],
    );
  }

  Widget _buildAbout(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
      children: [
        Text(
          'Sobre la comunidad',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        Text(
          _community.description,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        _InfoRow(
          icon: _community.isPrivate
              ? Icons.lock_outline_rounded
              : Icons.public_rounded,
          title: _community.isPrivate ? 'Grupo privado' : 'Grupo público',
          subtitle: _community.isPrivate
              ? 'Solo lo ve la gente que agreguen quienes lo administran.'
              : 'Cualquier persona con cuenta puede verlo y unirse.',
        ),
        _InfoRow(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Administración',
          subtitle: _members
              .where((member) => member.role != 'member')
              .map((member) => member.displayName)
              .join(', '),
        ),
      ],
    );
  }

  void _showOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_community.canManage) ...[
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Cambiar foto del grupo'),
                  onTap: () {
                    Navigator.pop(context);
                    _changePhoto('avatar');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.panorama_outlined),
                  title: const Text('Cambiar portada'),
                  onTap: () {
                    Navigator.pop(context);
                    _changePhoto('cover');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Editar grupo'),
                  onTap: () {
                    Navigator.pop(context);
                    _edit();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.person_add_alt_1_rounded),
                  title: const Text('Invitar personas'),
                  onTap: () {
                    Navigator.pop(context);
                    _invitePeople();
                  },
                ),
              ],
              if (_community.isOwner)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    'Eliminar grupo',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _delete();
                  },
                )
              else
                ListTile(
                  leading: Icon(
                    _joined ? Icons.logout_rounded : Icons.add_rounded,
                  ),
                  title: Text(_joined ? 'Dejar de seguir' : 'Unirme'),
                  onTap: () {
                    Navigator.pop(context);
                    _toggleMembership();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _compactNumber(int value) {
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
    return value.toString();
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: [
          TextSpan(
            text: value,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          TextSpan(
            text: ' $label',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.navy),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabHeaderDelegate extends SliverPersistentHeaderDelegate {
  _TabHeaderDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => 72;

  @override
  double get maxExtent => 72;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Colors.white,
      alignment: Alignment.bottomCenter,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _TabHeaderDelegate oldDelegate) => false;
}
