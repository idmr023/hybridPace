import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../models/app_features.dart';
import '../../models/summit.dart';
import '../../providers/auth_provider.dart';
import '../../services/sport_choice.dart';
import '../../services/summit_api.dart';
import '../../services/summit_live.dart';
import '../../utils/summit_text.dart';
import '../../widgets/climber_avatar.dart';
import '../../widgets/main_nav_bar.dart';
import '../../widgets/summit_3d_view.dart';
import '../../widgets/summit_hero.dart';
import '../../widgets/ui_kit.dart';
import '../../widgets/wallet_widgets.dart';
import '../arena/arena_create_screen.dart';
import '../duels/duels_screen.dart';
import '../main_shell.dart';
import '../profile_screen.dart';
import '../run_features/rf_common.dart';
import '../social/friends_screen.dart';
import '../wallet/wallet_screen.dart';
import 'summit_share_screen.dart';
import 'summit_stop_screen.dart';

/// La Expedición: una montaña por semana que se sube entrenando, y gana quien
/// llega primero. La montaña ocupa la pantalla; abajo va una línea con lo que
/// pasa y UN botón con lo que toca (pasar la parada, plantar la bandera o
/// entrenar). Puestos y mochila se abren solo si se piden. Ver docs/EXPEDICION.md.
class SummitScreen extends StatefulWidget {
  final SummitApi api;

  /// Cómo se compra una pieza (se cambia en los tests).
  final Future<bool> Function(BuildContext context, SummitGear gear)? buy;
  const SummitScreen({super.key, this.api = const SummitApi(), this.buy});

  @override
  State<SummitScreen> createState() => _SummitScreenState();
}

class _SummitScreenState extends State<SummitScreen> {
  final _live = SummitLive.instance;
  SummitState? _data;
  String? _error;
  bool _busy = false;
  bool _resultShown = false;

  static const _gearIcons = <String, IconData>{
    'gear_gorro': Icons.wb_sunny_outlined,
    'gear_impermeable': Icons.umbrella_outlined,
    'gear_abrigo': Icons.checkroom_outlined,
    'gear_crampones': Icons.ac_unit,
    'gear_cuerda': Icons.all_inclusive,
  };

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.buy == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ensureWalletLoaded(context);
      });
    }
  }

  void _show(SummitState d) {
    _live.update(d);
    if (!mounted) return;
    setState(() {
      _data = d;
      _error = null;
    });
    final result = d.result;
    if (result != null && result.rank > 0 && !_resultShown) {
      _resultShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showResult(result));
    }
  }

  Future<void> _load() async {
    try {
      _show(await widget.api.current());
    } catch (e) {
      if (mounted) setState(() => _error = rfError(e));
    }
  }

  Future<void> _guard(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claim({bool lastWeek = false}) => _guard(() async {
        final prize = await widget.api.claim(lastWeek: lastWeek);
        await _load();
        if (!mounted) return;
        if (widget.buy == null) ensureWalletLoaded(context, force: true);
        if (lastWeek) {
          rfSnack(context, '+${formatPasos(prize.reward)} pasos a tu billetera');
        } else {
          _celebrate(prize);
        }
      });

  Future<void> _cheer(SummitClimber c) => _guard(() async {
        await widget.api.cheer(c.id);
        if (mounted) rfSnack(context, 'Le mandaste ánimo a ${c.name}');
        await _load();
      });

  Future<void> _buy(SummitGear gear) async {
    final buy = widget.buy ??
        (BuildContext c, SummitGear g) => showWalletPurchaseSheet(
              c,
              itemId: g.id,
              title: g.name,
              subtitle: '${g.description}. No te hace subir más rápido: evita que subas a la mitad.',
              icon: _gearIcons[g.id] ?? Icons.backpack_outlined,
            );
    final bought = await buy(context, gear);
    if (bought && mounted) {
      rfSnack(context, '${gear.name}: listo, ya lo llevas puesto');
      await _load();
    }
  }

  Future<void> _openStop(SummitState d) async {
    final after = await Navigator.push<SummitState>(context, MaterialPageRoute(builder: (_) => SummitStopScreen(data: d, api: widget.api)));
    if (!mounted) return;
    after == null ? await _load() : _show(after);
  }

  /// A entrenar: la pestaña de lo que usa la cuenta.
  void _train() {
    final user = context.read<AuthProvider?>()?.user;
    MainShell.request.value = SportChoice.live(user).isNotEmpty
        ? MainShell.tabLive
        : ((user?.uses(AppFeature.gym) ?? true) ? MainShell.tabGym : MainShell.tabRun);
    Navigator.popUntil(context, (r) => r.isFirst);
  }

  Future<void> _go(Widget screen) async {
    await pushScreen(context, screen);
    if (mounted) await _load();
  }

  // ───── Pantalla ─────

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('La Expedición'),
        actions: [
          if (d != null)
            IconButton(
              key: const ValueKey('summitRules'),
              tooltip: '¿Cómo funciona?',
              icon: const Icon(Icons.help_outline),
              onPressed: () => _showRules(d),
            ),
        ],
      ),
      body: d == null
          ? (_error == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(children: [RfEmpty(icon: Icons.cloud_off, title: 'No se pudo cargar', subtitle: _error)]))
          : ValueListenableBuilder<Rivals?>(
              valueListenable: _live.rivals,
              builder: (context, chosen, _) {
                final crew = crewOf(d, chosen);
                final scene = LayoutBuilder(
                  builder: (_, box) => SummitMountain3D(mountain: d.mountain, climbers: onMountain(crew), onTap: (c) => _showClimber(d, c), height: box.maxHeight),
                );
                return LayoutBuilder(builder: (context, box) {
                  if (box.maxWidth < 900) {
                    return Column(children: [
                      Expanded(child: scene),
                      ConstrainedBox(constraints: BoxConstraints(maxHeight: box.maxHeight * 0.62), child: SingleChildScrollView(child: SafeArea(top: false, child: _panel(d, crew)))),
                    ]);
                  }
                  // Computadora: los puestos caben al lado, sin abrir nada.
                  return Row(children: [
                    Expanded(child: scene),
                    SizedBox(
                      width: 420,
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [_panel(d, crew, wide: true), _standings(context, d, chosen)]),
                      ),
                    ),
                  ]);
                });
              },
            ),
    );
  }

  /// Lo único que acompaña a la montaña: dónde voy y qué toca ahora.
  Widget _panel(SummitState d, List<SummitClimber> crew, {bool wide = false}) {
    final me = d.me;
    final missing = me != null && me.suffering && d.gate == null;
    final big = MediaQuery.textScalerOf(context).scale(16) > 21;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClimbBar(value: me?.frac ?? 0),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
            Text(d.mountain.expedition, key: const ValueKey('summitName'), style: AppTheme.titleLarge.copyWith(fontSize: 20)),
            Text(daysLeftWords(d.daysLeft), style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey)),
          ]),
          const SizedBox(height: 4),
          Text(summitLine(d, crew), key: const ValueKey('summitLine'), style: AppTheme.bodyLarge.copyWith(fontSize: 17)),
          const SizedBox(height: 12),
          _mainButton(d),
          const SizedBox(height: 4),
          if (!wide || missing)
            Flex(direction: big ? Axis.vertical : Axis.horizontal, crossAxisAlignment: big ? CrossAxisAlignment.stretch : CrossAxisAlignment.center, children: [
              for (final b in [
                if (!wide) _small('summitStandings', Icons.leaderboard_outlined, 'Puestos', () => _sheet((c) => _liveSheet((d, chosen) => _standings(c, d, chosen)))),
                _small('summitBag', Icons.backpack_outlined, 'Mochila', () => _sheet((c) => _liveSheet((d, _) => _bag(c, d))), color: missing ? AppTheme.gold : null),
                _small('summitDuels', Icons.sports_mma_outlined, 'Duelos', () => _go(const DuelsScreen())),
              ])
                big ? b : Expanded(child: b),
            ])
          else
            Row(children: [
              Expanded(child: _small('summitBag', Icons.backpack_outlined, 'Mochila', () => _sheet((c) => _liveSheet((d, _) => _bag(c, d))))),
              Expanded(child: _small('summitDuels', Icons.sports_mma_outlined, 'Duelos', () => _go(const DuelsScreen()))),
            ]),
        ]),
      ),
    ]);
  }

  Widget _small(String key, IconData icon, String label, VoidCallback onTap, {Color? color}) => TextButton.icon(
        key: ValueKey(key),
        style: TextButton.styleFrom(
          foregroundColor: color ?? AppTheme.white,
          iconColor: color ?? AppTheme.primary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 16, fontWeight: FontWeight.w600),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 21),
        label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
      );

  /// Un solo botón grande: lo que toca ahora.
  Widget _mainButton(SummitState d) {
    final (String key, IconData icon, String label, VoidCallback onTap) = switch (d) {
      _ when d.lastWeek != null => ('summitClaimLast', Icons.flag, 'Cobrar ${formatPasos(d.lastWeek!.reward)} pasos', () => _claim(lastWeek: true)),
      _ when d.canClaim => ('summitClaim', Icons.flag, 'Plantar mi bandera', _claim),
      _ when d.gate != null => ('summitStop', Icons.directions_run, 'Pasar la parada', () => _openStop(d)),
      _ when d.claimed => ('summitShare', Icons.ios_share, 'Compartir mi cumbre', () => _go(SummitShareScreen(data: d))),
      _ => ('summitTrain', Icons.directions_run, 'Entrenar', _train),
    };
    return FilledButton.icon(
      key: ValueKey(key),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 18, fontWeight: FontWeight.w700)),
      onPressed: _busy ? null : onTap,
      icon: Icon(icon),
      label: Text(label, textAlign: TextAlign.center),
    );
  }

  // ───── Puestos y mochila ─────

  String _zoneLabel(SummitState d, String kind) => d.mountain.zones.where((z) => z.kind == kind).map((z) => z.label).firstOrNull ?? 'Base';

  String _statusOf(SummitState d, SummitClimber c) {
    if (c.summited) return 'En la cima';
    final where = '${summitMeters(c.altitudeM)} m';
    if (c.fatigued) return '$where · cansancio, bajando';
    if (c.suffering) return '$where · sin equipo, sube lento';
    return '$where · ${_zoneLabel(d, c.zone).toLowerCase()}';
  }

  /// Una hoja que se pone al día si cambia la montaña (al animar o comprar).
  Widget _liveSheet(Widget Function(SummitState d, Rivals? chosen) build) => ListenableBuilder(
        listenable: Listenable.merge([_live.state, _live.rivals]),
        builder: (_, _) => build(_live.state.value ?? _data!, _live.rivals.value),
      );

  Widget _standings(BuildContext context, SummitState d, Rivals? chosen) {
    final shown = rivalsShown(d, chosen);
    final crew = crewOf(d, chosen);
    final bonus = ((d.rules['placeBonus'] as List?) ?? const [2000, 1000, 500]).cast<num>();
    final quiet = AppTheme.bodyMedium.copyWith(color: AppTheme.grey);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d.level.length > 1)
        SlideSwitch(
          options: const [(ValueKey('rivalsFriends'), Icons.people_outline, 'Amigos'), (ValueKey('rivalsLevel'), Icons.bar_chart, 'De mi nivel')],
          selected: shown == Rivals.friends ? 0 : 1,
          onSelected: (i) => _live.chooseRivals(i == 0 ? Rivals.friends : Rivals.level),
        ),
      if (chosen == Rivals.friends && d.friends.length < 2 || shown == Rivals.friends && crew.length < 3)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.friends.length < 2 ? 'Aún no subes con amigos.' : 'Con más amigos se pone mejor.', style: AppTheme.bodyLarge),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('summitInvite'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () => _go(const FriendsScreen()),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Invitar a un amigo'),
            ),
          ]),
        ),
      const SizedBox(height: 8),
      for (final (i, c) in crew.indexed) _climberRow(d, c, i + 1, shown == Rivals.level ? crew.length : 0),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Text(
          shown == Rivals.friends
              ? 'Gana quien planta primero su bandera: ${formatPasos(bonus[0].toInt())} pasos extra, ${formatPasos(bonus[1].toInt())} para el segundo puesto y ${formatPasos(bonus[2].toInt())} para el tercero.'
              : 'Gente que entrena parecido a ti. El lunes, ${d.groupUp == 1 ? 'el primer puesto gana' : 'los ${d.groupUp} primeros ganan'} puntos de nivel${d.groupDown > 0 ? ' y ${d.groupDown == 1 ? 'el último pierde' : 'los ${d.groupDown} últimos pierden'} algunos' : ''}.',
          style: quiet,
        ),
      ),
      if (d.cheers.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text('Te animaron: ${d.cheers.toSet().join(', ')}.', key: const ValueKey('summitCheers'), style: AppTheme.bodyMedium),
        ),
    ]);
  }

  Widget _climberRow(SummitState d, SummitClimber c, int position, int groupSize) {
    final up = groupSize > 0 && position <= d.groupUp;
    final down = groupSize > 0 && position > groupSize - d.groupDown;
    return InkWell(
      key: ValueKey('summitRow_${c.id}'),
      onTap: () => _showClimber(d, c),
      child: Container(
        color: c.isMe ? AppTheme.primary.withValues(alpha: 0.12) : null,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(children: [
          SizedBox(width: 30, child: Text('$position', style: AppTheme.titleLarge.copyWith(color: position <= 3 ? AppTheme.gold : AppTheme.grey))),
          ClimberAvatar(look: c.look, height: 38, headOnly: true, mood: summitMood(c)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.isMe ? '${c.name} (tú)' : c.name, style: AppTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(_statusOf(d, c), style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey), maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (c.summited) Icon(Icons.flag, size: 20, color: AppTheme.tertiary),
          if (up) Icon(Icons.keyboard_double_arrow_up, size: 20, color: AppTheme.tertiary, semanticLabel: 'gana puntos de nivel'),
          if (down) Icon(Icons.keyboard_double_arrow_down, size: 20, color: AppTheme.grey, semanticLabel: 'pierde puntos de nivel'),
        ]),
      ),
    );
  }

  Widget _bag(BuildContext context, SummitState d) {
    final next = d.next;
    final later = [for (final g in next?.gear ?? const <SummitGear>[]) if (!d.gear.any((x) => x.id == g.id)) g];
    final big = MediaQuery.textScalerOf(context).scale(16) > 21;
    Widget row(SummitGear g) => NavRow(
          key: ValueKey('summitGear_${g.id}'),
          icon: _gearIcons[g.id] ?? Icons.backpack_outlined,
          iconColor: g.neededNow ? AppTheme.gold : null,
          title: g.name,
          subtitle: '${g.neededNow && !g.owned ? 'Te hace falta ahora' : g.description}${big && !g.owned ? ' · ${formatPasos(g.price)} pasos' : ''}',
          onTap: g.owned ? () {} : () => _buy(g),
          trailing: g.owned ? Icon(Icons.check, size: 22, color: AppTheme.tertiary, semanticLabel: 'Lo tienes') : big ? null : Text('${formatPasos(g.price)} pasos', style: AppTheme.bodyMedium.copyWith(color: AppTheme.gold, fontWeight: FontWeight.w600)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Mi mochila', style: AppTheme.headlineLarge),
          const SizedBox(height: 4),
          Text('Cada tramo pide una pieza. Sin ella igual subes, pero a la mitad.', style: AppTheme.bodyLarge),
        ]),
      ),
      for (final g in d.gear) row(g),
      if (later.isNotEmpty) ...[SectionLabel('Para la próxima: ${next!.name}'), for (final g in later) row(g)],
      const SectionLabel('Mi personaje'),
      NavRow(key: const ValueKey('summitLook'), icon: Icons.face_outlined, title: 'Cara y pelo', subtitle: 'En tu perfil', onTap: () => _go(const ProfileScreen())),
      NavRow(key: const ValueKey('summitShop'), icon: Icons.checkroom_outlined, title: 'Ropa y estelas', subtitle: 'En la tienda, con tus pasos', onTap: () => _go(const WalletScreen())),
    ]);
  }

  // ───── Hojas ─────

  static const _sheetShape = RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radius)));

  Future<void> _sheet(WidgetBuilder builder) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppTheme.surface,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        shape: _sheetShape,
        builder: (c) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.8),
          child: SafeArea(top: false, child: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 24), child: builder(c))),
        ),
      );

  /// Mensaje corto con el personaje arriba: la cumbre o cómo quedó la semana.
  Future<void> _news({required Widget hero, required String title, required String text, required List<Widget> Function(BuildContext) actions, required Key id}) => _sheet((c) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: hero),
          const SizedBox(height: 12),
          Text(title, key: id, textAlign: TextAlign.center, style: AppTheme.displayMedium),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: AppTheme.bodyLarge.copyWith(fontSize: 17)),
          const SizedBox(height: 20),
          ...actions(c),
        ]),
      ));

  Widget _myAvatar({bool flag = false}) {
    final me = _data?.me;
    return me == null ? const SizedBox.shrink() : ClimberAvatar3D(look: me.look, stage: me.stage, height: 180, flag: flag);
  }

  void _celebrate(SummitPrize prize) {
    final d = _data;
    if (d == null) return;
    final place = prize.racers > 1 && prize.position > 0 ? (prize.position == 1 ? 'Fuiste quien llegó primero. ' : 'Llegaste en el puesto ${prize.position} de ${prize.racers}. ') : '';
    final bonus = prize.bonus > 0 ? ', ${formatPasos(prize.bonus)} de ellos por tu puesto' : '';
    _news(
      id: const ValueKey('summitWon'),
      hero: _myAvatar(flag: true),
      title: '¡Cumbre!',
      text: '${place}Ganaste ${formatPasos(prize.reward)} pasos$bonus.',
      actions: (c) => [
        FilledButton.icon(
          key: const ValueKey('summitShareNow'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () {
            Navigator.pop(c);
            _go(SummitShareScreen(data: d));
          },
          icon: const Icon(Icons.ios_share),
          label: const Text('Compartir mi cumbre'),
        ),
        TextButton(style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => Navigator.pop(c), child: const Text('Listo')),
      ],
    );
  }

  Future<void> _showResult(SummitResult r) async {
    if (!mounted) return;
    final n = r.pointsDelta;
    final level = n == 0 ? '' : (n > 0 ? 'Ganaste $n puntos de nivel.' : 'Perdiste ${-n} puntos de nivel.');
    await _news(
      id: const ValueKey('summitResult'),
      hero: _myAvatar(),
      title: r.rank == 1 ? 'Ganaste la semana' : 'Quedaste en el puesto ${r.rank}',
      text: ['Así terminó la semana pasada con la gente de tu nivel.', if (level.isNotEmpty) level, 'Esta semana hay otra montaña.'].join(' '),
      actions: (c) => [
        FilledButton(key: const ValueKey('summitResultOk'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)), onPressed: () => Navigator.pop(c), child: const Text('A subir')),
      ],
    );
    widget.api.seenResult(r.week).catchError((Object e) => debugPrint('[Summit] $e'));
  }

  void _showClimber(SummitState d, SummitClimber c) {
    final needed = {for (final z in d.mountain.zones) if (z.gear != null) z.gear!.id};
    _sheet((sheet) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: ClimberAvatar3D(look: c.look, stage: c.stage, height: 190, gear: c.gear.where(needed.contains).toSet(), mood: summitMood(c), flag: c.summited)),
            const SizedBox(height: 12),
            Text(c.isMe ? '${c.name} (tú)' : c.name, key: const ValueKey('climberSheetName'), textAlign: TextAlign.center, style: AppTheme.headlineLarge),
            const SizedBox(height: 4),
            Text('${_statusOf(d, c)} · nivel ${c.level}', textAlign: TextAlign.center, style: AppTheme.bodyLarge),
            const SizedBox(height: 4),
            Text('Entrenó ${c.activeDays} de los últimos 28 días', textAlign: TextAlign.center, style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey)),
            if (!c.isMe) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const ValueKey('climberCheer'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: c.cheeredByMe
                    ? null
                    : () {
                        Navigator.pop(sheet);
                        _cheer(c);
                      },
                icon: const Icon(Icons.campaign_outlined),
                label: Text(c.cheeredByMe ? 'Ya le diste ánimo hoy' : 'Dar ánimo'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('climberChallenge'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () {
                  Navigator.pop(sheet);
                  _go(c.isFriend ? ArenaCreateScreen(friendId: c.id) : const DuelsScreen());
                },
                icon: const Icon(Icons.sports_mma_outlined),
                label: Text(c.isFriend ? 'Retar' : 'Buscar un duelo'),
              ),
            ],
          ]),
        ));
  }

  void _showRules(SummitState d) {
    int pct(String key, int fallback) => (((d.rules[key] as num?)?.toDouble() ?? fallback / 100) * 100).round();
    final rest = (d.rules['restDays'] as num?)?.toInt() ?? 2;
    final reward = (d.rules['reward'] as num?)?.toInt() ?? 3000;
    final lines = <(IconData, String, String)>[
      (Icons.terrain_outlined, 'Una montaña por semana', 'Empieza el lunes y todos salen de abajo. Gana quien planta primero su bandera arriba.'),
      (Icons.directions_run, 'Se sube entrenando', 'Cuentan tus pasos, correr, bici, nadar, el gimnasio, cumplir tu plan y los duelos. En un día subes como mucho el ${pct('dayCap', 20)} %: se necesitan unos 5 días, no uno enorme.'),
      (Icons.pan_tool_outlined, 'Hay paradas', 'Para seguir te toca moverte (saltar, marchar o aguantar en un pie) o hacer algo en la app. Lo que entrenes mientras tanto se guarda.'),
      (Icons.backpack_outlined, 'Lleva tu mochila', 'Cada tramo pide una pieza. Sin ella subes a la mitad.'),
      (Icons.bedtime_outlined, 'Descansar vale', 'Puedes parar $rest días seguidos. Después bajas un poco cada día, nunca más abajo del último campamento.'),
      (Icons.flag_outlined, 'Siempre hay premio', 'Llegar arriba da ${formatPasos(reward)} pasos, aunque subas por tu cuenta. Los tres primeros ganan más.'),
    ];
    _sheet((_) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('¿Cómo funciona?', style: AppTheme.headlineLarge),
            for (final (icon, title, text) in lines)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, color: AppTheme.primary, size: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: AppTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(text, style: AppTheme.bodyLarge),
                    ]),
                  ),
                ]),
              ),
          ]),
        ));
  }
}
