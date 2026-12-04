import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Foto de la persona o su inicial si todavía no tiene una.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.url,
    this.size = 46,
  });

  final String name;
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (url.isNotEmpty) return Avatar(url: url, size: size);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: AppColors.brandGradient,
        shape: BoxShape.circle,
      ),
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}

/// Personas que coinciden con [query].
class PeopleResults extends StatefulWidget {
  const PeopleResults({
    super.key,
    required this.query,
    required this.onTap,
    this.excludedIds = const {},
    this.actionLabel,
  });

  final String query;
  final ValueChanged<Person> onTap;
  final Set<String> excludedIds;

  /// Texto del botón de cada fila; sin él, la fila solo se abre al tocarla.
  final String? actionLabel;

  @override
  State<PeopleResults> createState() => _PeopleResultsState();
}

class _PeopleResultsState extends State<PeopleResults> {
  Timer? _debounce;
  List<Person> _people = const [];
  bool _loading = false;
  String? _error;

  /// Identifica la última búsqueda: una respuesta anterior se descarta.
  int _sequence = 0;

  bool get _active =>
      AppServices.instance.hasSession && widget.query.trim().length >= 2;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant PeopleResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query.trim() != widget.query.trim()) _schedule();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _schedule() {
    _debounce?.cancel();
    final sequence = ++_sequence;
    if (!_active) {
      _people = const [];
      _loading = false;
      _error = null;
      return;
    }
    _loading = true;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _search(sequence, widget.query.trim()),
    );
  }

  Future<void> _search(int sequence, String query) async {
    try {
      final rows = await AppServices.instance.api.searchUsers(query);
      if (!mounted || sequence != _sequence) return;
      setState(() {
        _people = rows.map(Person.fromApi).toList();
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || sequence != _sequence) return;
      setState(() {
        _people = const [];
        _loading = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return const SizedBox.shrink();
    final visible = _people
        .where((person) => !widget.excludedIds.contains(person.id))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 6),
          child: Text(
            'Personas',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (_loading)
          const LinearProgressIndicator(minHeight: 2)
        else if (_error != null)
          _message(context, _error!)
        else if (visible.isEmpty)
          _message(context, 'No encontramos personas con ese nombre.')
        else
          for (final person in visible)
            ListTile(
              onTap: () => widget.onTap(person),
              leading: PersonAvatar(
                name: person.displayName,
                url: person.avatarUrl,
              ),
              title: Text(
                person.displayName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text('@${person.username}'),
              trailing: widget.actionLabel == null
                  ? const Icon(Icons.chevron_right_rounded)
                  : TextButton(
                      onPressed: () => widget.onTap(person),
                      child: Text(widget.actionLabel!),
                    ),
            ),
      ],
    );
  }

  Widget _message(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// Buscador de personas a pantalla completa.
class PeopleSearchScreen extends StatefulWidget {
  const PeopleSearchScreen({
    super.key,
    required this.title,
    required this.onTap,
    this.excludedIds = const {},
    this.actionLabel,
  });

  final String title;
  final ValueChanged<Person> onTap;
  final Set<String> excludedIds;
  final String? actionLabel;

  @override
  State<PeopleSearchScreen> createState() => _PeopleSearchScreenState();
}

class _PeopleSearchScreenState extends State<PeopleSearchScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              key: const Key('people-search-field'),
              controller: _controller,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Nombre o usuario',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          if (_controller.text.trim().length < 2)
            const EmptyState(
              icon: Icons.person_search_rounded,
              title: 'Busca personas',
              message: 'Escribe al menos dos letras.',
            )
          else
            PeopleResults(
              query: _controller.text,
              onTap: widget.onTap,
              excludedIds: widget.excludedIds,
              actionLabel: widget.actionLabel,
            ),
        ],
      ),
    );
  }
}
