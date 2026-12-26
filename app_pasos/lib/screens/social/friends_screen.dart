import 'dart:async';

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../services/run_features_api.dart';
import '../../widgets/player_avatar.dart';
import '../arena/arena_create_screen.dart';
import '../run_features/rf_common.dart';

/// Red de amigos: buscar por usuario, solicitudes recibidas (aceptar o
/// rechazar), enviadas (cancelar) y la lista de amigos (quitar). Ver
/// docs/FRIENDS.md.
class FriendsScreen extends StatefulWidget {
  /// Para tests: otra fuente de datos.
  final FriendsApi? api;
  const FriendsScreen({super.key, this.api});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

/// Lo que usa la pantalla (en tests se reemplaza).
class FriendsApi {
  const FriendsApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;
  Future<Map<String, dynamic>> list() => _api.friends();
  Future<Map<String, dynamic>> search(String q) => _api.searchFriends(q);
  Future<Map<String, dynamic>> request(String userId) => _api.requestFriend(userId);
  Future<Map<String, dynamic>> accept(String id) => _api.acceptFriend(id);
  Future<Map<String, dynamic>> remove(String id) => _api.removeFriend(id);
}

class _FriendsScreenState extends State<FriendsScreen> {
  late final FriendsApi _api = widget.api ?? const FriendsApi();
  final _search = TextEditingController();
  Timer? _debounce;
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _results = const [];
  bool _searching = false;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _list(String key) =>
      ((_data?[key] as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<void> _load() async {
    try {
      final d = await _api.list();
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = rfError(e));
    }
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _results = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final d = await _api.search(q.trim());
        if (!mounted || _search.text.trim() != q.trim()) return;
        setState(() {
          _results = (d['users'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          _searching = false;
        });
      } catch (e) {
        if (mounted) {
          setState(() => _searching = false);
          rfSnack(context, rfError(e));
        }
      }
    });
  }

  /// Ejecuta una acción sobre `key` (id de usuario o de solicitud) y recarga.
  Future<void> _act(String key, Future<Map<String, dynamic>> Function() call, {String? userId, String? done}) async {
    setState(() => _busy.add(key));
    try {
      final d = await call();
      final rel = d['relation']?.toString();
      if (rel != null && userId != null) {
        _results = [for (final u in _results) u['_id'] == userId ? {...u, 'relation': rel} : u];
      }
      await _load();
      if (mounted && done != null) rfSnack(context, done);
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _confirmRemove(Map<String, dynamic> item) async {
    final name = (item['user'] as Map)['name'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Quitar a $name?'),
        content: const Text('Dejarán de ser amigos. Los retos que ya tengan siguen igual.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Quitar')),
        ],
      ),
    );
    final id = item['id'].toString();
    if (ok == true) await _act(id, () => _api.remove(id));
  }

  Widget _person(Map user, {Widget? trailing, String? subtitle}) => ListTile(
        leading: PlayerAvatar(radius: 20, avatarType: user['avatar']?.toString()),
        title: Text(user['name']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle ?? '@${user['username']}', maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: trailing,
      );

  Widget _title(String text) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: RfSectionTitle(text));

  static const _spinner = SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2));

  Widget _searchTrailing(Map<String, dynamic> u) {
    final id = u['_id'].toString();
    if (_busy.contains(id)) return _spinner;
    switch (u['relation']) {
      case 'friends':
        return const Chip(label: Text('Amigos'), avatar: Icon(Icons.check, size: 16));
      case 'outgoing':
        return const Chip(label: Text('Enviada'));
      case 'incoming':
        return FilledButton(
          key: ValueKey('acceptSearch_$id'),
          onPressed: () => _act(id, () => _api.request(id), userId: id, done: '¡Ahora son amigos!'),
          child: const Text('Aceptar'),
        );
      default:
        return FilledButton.icon(
          key: ValueKey('addFriend_$id'),
          onPressed: () => _act(id, () => _api.request(id), userId: id, done: 'Solicitud enviada'),
          icon: const Icon(Icons.person_add_alt_1, size: 18),
          label: const Text('Agregar'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = _list('friends');
    final incoming = _list('incoming');
    final outgoing = _list('outgoing');
    final searching = _search.text.trim().length >= 2;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis amigos')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (_data != null && _data!['enabled'] == false)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text('Activa «Retos entre amigos» en Perfil → Funciones de la app para agregar amigos.',
                    style: TextStyle(color: AppTheme.grey)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                key: const ValueKey('friendSearch'),
                controller: _search,
                onChanged: _onQuery,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Buscar por usuario o nombre',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _onQuery('');
                          },
                        ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            if (searching) ...[
              if (_searching) const LinearProgressIndicator(minHeight: 2),
              if (!_searching && _results.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nadie con ese nombre usa retos entre amigos.', style: TextStyle(color: AppTheme.grey)),
                ),
              for (final u in _results) _person(u, trailing: _searchTrailing(u)),
              const Divider(),
            ],
            if (_data == null && _error == null)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            if (_data == null && _error != null) RfEmpty(icon: Icons.cloud_off, title: 'No se pudo cargar', subtitle: _error),
            if (incoming.isNotEmpty) ...[
              _title('Solicitudes (${incoming.length})'),
              for (final f in incoming) _incomingTile(f),
            ],
            if (_data != null) ...[
              _title('Amigos (${friends.length})'),
              if (friends.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text('Busca a alguien por su usuario y envíale una solicitud. Cuando acepte, verás sus carreras y podrán retarse.',
                      style: TextStyle(color: AppTheme.grey)),
                ),
              for (final f in friends)
                _person(f['user'] as Map,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        key: ValueKey('challenge_${(f['user'] as Map)['_id']}'),
                        tooltip: 'Retar',
                        icon: const Icon(Icons.sports_mma_outlined),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ArenaCreateScreen(friendId: (f['user'] as Map)['_id'].toString()),
                        )),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Opciones',
                        onSelected: (_) => _confirmRemove(f),
                        itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Quitar amigo'))],
                      ),
                    ])),
            ],
            if (outgoing.isNotEmpty) ...[
              _title('Enviadas'),
              for (final f in outgoing)
                _person(f['user'] as Map,
                    subtitle: 'Esperando respuesta',
                    trailing: _busy.contains(f['id'].toString())
                        ? _spinner
                        : TextButton(
                            onPressed: () => _act(f['id'].toString(), () => _api.remove(f['id'].toString())),
                            child: const Text('Cancelar'),
                          )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _incomingTile(Map<String, dynamic> f) {
    final id = f['id'].toString();
    final busy = _busy.contains(id);
    return _person(
      f['user'] as Map,
      trailing: busy
          ? _spinner
          : Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                key: ValueKey('decline_$id'),
                tooltip: 'Rechazar',
                onPressed: () => _act(id, () => _api.remove(id)),
                icon: const Icon(Icons.close),
              ),
              FilledButton(
                key: ValueKey('accept_$id'),
                onPressed: () => _act(id, () => _api.accept(id), done: '¡Ahora son amigos!'),
                child: const Text('Aceptar'),
              ),
            ]),
    );
  }
}
