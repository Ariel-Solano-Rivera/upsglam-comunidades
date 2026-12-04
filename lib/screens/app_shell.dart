import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import 'communities_screen.dart';
import 'create_screen.dart';
import 'discover_screen.dart';
import 'group_detail_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _createIndex = 2;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    AppServices.instance.feedRevision.addListener(_showFeed);
    AppServices.instance.activity.start();
  }

  @override
  void dispose() {
    AppServices.instance.feedRevision.removeListener(_showFeed);
    super.dispose();
  }

  void _showFeed() => setState(() => _index = 0);

  void _selectTab(int value) {
    if (value != _createIndex) {
      setState(() => _index = value);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const CreateScreen(),
      ),
    );
  }

  void _openCommunity(Community community) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupDetailScreen(community: community),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        onOpenCommunity: _openCommunity,
        onOpenDiscover: () => setState(() => _index = 1),
      ),
      DiscoverScreen(onOpenCommunity: _openCommunity),
      const SizedBox.shrink(), // "Crear" se abre como pantalla completa.
      CommunitiesScreen(
        onOpenCommunity: _openCommunity,
        onOpenDiscover: () => setState(() => _index = 1),
      ),
      ProfileScreen(onSignOut: widget.onSignOut),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _selectTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Inicio',
            ),
            const NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore_rounded),
              label: 'Explorar',
            ),
            NavigationDestination(
              icon: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  gradient: AppColors.brandGradient,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: AppColors.goldBright,
                ),
              ),
              label: 'Crear',
            ),
            const NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups_rounded),
              label: 'Grupos',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Perfil',
            ),
          ],
        ),
      ),
    );
  }
}
