import 'dart:async';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../services/club_directory.dart';

/// Elegir un team al crear la cuenta: buscar en la lista pública o escribir
/// el código de invitación. Avisa el club elegido (o null) con [onChanged].
class ClubPicker extends StatefulWidget {
  final ClubChoice? selected;
  final ValueChanged<ClubChoice?> onChanged;
  final ClubDirectory directory;

  const ClubPicker({super.key, required this.selected, required this.onChanged, this.directory = const ClubDirectory()});

  @override
  State<ClubPicker> createState() => _ClubPickerState();
}

class _ClubPickerState extends State<ClubPicker> {
  final _search = TextEditingController();
  final _code = TextEditingController();
  Timer? _debounce;
  List<ClubChoice>? _clubs; // null = cargando
  String? _listError;
  String? _codeError;
  bool _checkingCode = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _clubs = null;
      _listError = null;
    });
    try {
      final clubs = await widget.directory.search(_search.text);
      if (!mounted || request != _request) return;
      setState(() => _clubs = clubs);
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _clubs = const [];
        _listError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _useCode() async {
    final code = _code.text.trim();
    if (code.length < 4 || _checkingCode) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checkingCode = true;
      _codeError = null;
    });
    try {
      final club = await widget.directory.byCode(code);
      if (!mounted) return;
      widget.onChanged(club);
    } catch (e) {
      if (!mounted) return;
      setState(() => _codeError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _checkingCode = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    if (selected != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tu team', style: AppTheme.labelLarge),
          const SizedBox(height: 10),
          ClubChoiceTile(club: selected, selected: true, onTap: null),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => widget.onChanged(null), child: const Text('Elegir otro')),
          ),
        ],
      );
    }
    final clubs = _clubs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¿Tienes un código de invitación?', style: AppTheme.labelLarge),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('club-code'),
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _useCode(),
                decoration: InputDecoration(labelText: 'Código del club', errorText: _codeError, prefixIcon: const Icon(Icons.key_outlined)),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 52,
              child: OutlinedButton(onPressed: _checkingCode ? null : _useCode, child: Text(_checkingCode ? '…' : 'Buscar')),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('O elige uno de la lista', style: AppTheme.labelLarge),
        const SizedBox(height: 10),
        TextField(
          controller: _search,
          onChanged: _onSearch,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(labelText: 'Buscar por nombre', prefixIcon: Icon(Icons.search)),
        ),
        const SizedBox(height: 12),
        if (clubs == null)
          const Padding(padding: EdgeInsets.all(16), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
        else if (_listError != null)
          Row(
            children: [
              Expanded(child: Text(_listError!, style: AppTheme.bodySmall.copyWith(color: AppTheme.error))),
              TextButton(onPressed: _load, child: const Text('Reintentar')),
            ],
          )
        else if (clubs.isEmpty)
          Text(
            _search.text.trim().length >= 2
                ? 'Ningún club con ese nombre. Si tu team te dio un código, escríbelo arriba.'
                : 'Aún no hay clubes en la lista. Si tu team te dio un código, escríbelo arriba.',
            style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
          )
        else
          for (final c in clubs) ClubChoiceTile(club: c, selected: false, onTap: () => widget.onChanged(c)),
      ],
    );
  }
}

/// Fila de un club con su color.
class ClubChoiceTile extends StatelessWidget {
  final ClubChoice club;
  final bool selected;
  final VoidCallback? onTap;

  /// Texto bajo el nombre (por defecto, miembros y descripción del club).
  final String? subtitle;

  const ClubChoiceTile({super.key, required this.club, required this.selected, required this.onTap, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.accents[club.accent] ?? AppTheme.brand;
    final members = club.membersCount == 1 ? '1 miembro' : '${club.membersCount} miembros';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.corners,
          side: BorderSide(color: selected ? color : AppTheme.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                ClubBadge(name: club.name, color: color, logoUrl: clubLogoUrl(club.id, club.logoVersion)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(child: Text(club.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.titleMedium)),
                          if (club.verified) const VerifiedMark(),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        // Un club hallado por código puede no estar verificado: se avisa.
                        subtitle ?? (club.code != null && !club.verified ? '$members · sin verificar' : (club.description.isEmpty ? members : '$members · ${club.description}')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (selected) Icon(Icons.check_circle, size: 22, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Marca de club verificado por HybridPace, junto al nombre.
class VerifiedMark extends StatelessWidget {
  final double size;
  const VerifiedMark({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Icon(Icons.verified, size: size, color: AppTheme.tertiary, semanticLabel: 'Club verificado'),
      );
}

/// Insignia del club: su logo o, si no tiene (o no carga), sus iniciales
/// sobre su color.
class ClubBadge extends StatelessWidget {
  final String name;
  final Color color;
  final double size;

  /// Ver `clubLogoUrl`; null = iniciales.
  final String? logoUrl;

  const ClubBadge({super.key, required this.name, required this.color, this.size = 36, this.logoUrl});

  static String initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    final text = words.length == 1 ? words.first.characters.take(2).toString() : '${words[0].characters.first}${words[1].characters.first}';
    return text.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final letters = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: AppTheme.corners),
      child: Text(initials(name), style: AppTheme.titleMedium.copyWith(color: Colors.white, fontSize: size * 0.38)),
    );
    final url = logoUrl;
    if (url == null) return letters;
    return ClipRRect(
      borderRadius: AppTheme.corners,
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: 'Logo de $name',
        // Mientras carga o si falla, las iniciales.
        frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : letters,
        errorBuilder: (_, _, _) => letters,
      ),
    );
  }
}
