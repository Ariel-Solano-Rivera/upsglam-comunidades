import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';
import 'user_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, required this.onOpenCommunity});

  final ValueChanged<Community> onOpenCommunity;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _searchController = TextEditingController();
  String _category = 'Para ti';
  List<Community> _communities = const [];
  String? _joiningId;

  static const _categories = ['Para ti', ...communityCategories];

  @override
  void initState() {
    super.initState();
    AppServices.instance.communitiesRevision.addListener(_load);
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await AppServices.instance.api.communities();
      if (!mounted) return;
      setState(() {
        _communities = values
            .map(Community.fromApi)
            .where((community) => !community.isJoined)
            .toList();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _join(Community community) async {
    if (_joiningId != null) return;
    setState(() => _joiningId = community.id);
    try {
      await AppServices.instance.api.joinCommunity(community.id);
      AppServices.instance.communitiesChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ya eres parte de ${community.name}. Está en Grupos.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _joiningId = null);
    }
  }

  @override
  void dispose() {
    AppServices.instance.communitiesRevision.removeListener(_load);
    _searchController.dispose();
    super.dispose();
  }

  List<Community> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    return _communities.where((community) {
      final matchesCategory =
          _category == 'Para ti' || community.category == _category;
      final matchesQuery =
          query.isEmpty ||
          community.name.toLowerCase().contains(query) ||
          community.description.toLowerCase().contains(query) ||
          community.category.toLowerCase().contains(query);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 66,
        title: Text(
          'Explorar',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Busca personas o grupos',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              color: Colors.white,
              height: 54,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  final selected = category == _category;
                  return ChoiceChip(
                    label: Text(category),
                    selected: selected,
                    onSelected: (_) => setState(() => _category = category),
                    selectedColor: AppColors.ink,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppColors.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    side: const BorderSide(color: AppColors.line),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  );
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: PeopleResults(
              query: _searchController.text,
              onTap: (person) => openUser(context, person.id),
            ),
          ),
          if (_searchController.text.isEmpty && _category == 'Para ti') ...[
            SliverToBoxAdapter(child: _buildFeatured(context)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 26, 18, 14),
                child: SectionHeading(
                  title: 'Grupos para unirte',
                  subtitle: 'Todavía no perteneces a estos grupos',
                  actionLabel: 'Actualizar',
                  onAction: _load,
                ),
              ),
            ),
          ] else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 12),
                child: Text(
                  '${_filtered.length} ${_filtered.length == 1 ? 'comunidad' : 'comunidades'}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
          if (_filtered.isEmpty)
            SliverToBoxAdapter(
              child: _communities.isEmpty
                  ? const EmptyState(
                      icon: Icons.groups_outlined,
                      title: 'No hay grupos nuevos',
                      message: 'Ya estás en todos, o crea uno en Grupos.',
                    )
                  : const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No hay grupos que coincidan',
                      message:
                          'Prueba otra palabra o explora una categoría diferente.',
                    ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 100),
              sliver: SliverList.separated(
                itemCount: _filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final community = _filtered[index];
                  return CommunityListTile(
                    community: community,
                    joined: false,
                    onTap: () => widget.onOpenCommunity(community),
                    onJoin: () => _join(community),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFeatured(BuildContext context) {
    if (_communities.isEmpty) return const SizedBox.shrink();
    final featured = _communities.length > 1
        ? _communities[1]
        : _communities.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
      child: GestureDetector(
        onTap: () => widget.onOpenCommunity(featured),
        child: Container(
          height: 254,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RemoteImage(url: featured.coverUrl),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x10000000), Color(0xD9000000)],
                    stops: [0.3, 1],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                top: 18,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        color: AppColors.gold,
                        size: 16,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'DESTACADA',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 10,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  featured.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 22,
                                  ),
                                ),
                              ),
                              if (featured.isVerified) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${featured.members} miembros · ${featured.posts} publicaciones',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_forward_rounded),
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
