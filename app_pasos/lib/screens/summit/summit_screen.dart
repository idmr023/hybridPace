import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/summit.dart';
import '../../services/summit_api.dart';
import '../../services/summit_live.dart';
import '../../widgets/climber_avatar.dart';
import '../../widgets/summit_3d_view.dart';
import '../../widgets/summit_mountain.dart';
import '../../widgets/ui_kit.dart';
import '../../widgets/wallet_widgets.dart';
import '../arena/arena_create_screen.dart';
import '../duels/duels_screen.dart';
import '../run_features/rf_common.dart';
import 'summit_share_screen.dart';

/// La Expedición: una montaña por semana que se sube entrenando. Salen tus amigos (y,
/// si son pocos, tu grupo de liga) cada uno a su altura. El equipo no da
/// ventaja: sin la pieza de un tramo se sube a la mitad. Ver docs/EXPEDICION.md.
class SummitScreen extends StatefulWidget {
  final SummitApi api;

  /// Cómo se compra una pieza (se cambia en los tests).
  final Future<bool> Function(BuildContext context, SummitGear gear)? buy;
  const SummitScreen({super.key, this.api = const SummitApi(), this.buy});

  @override
  State<SummitScreen> createState() => _SummitScreenState();
}

class _SummitScreenState extends State<SummitScreen> {
  SummitState? _data;
  String? _error;
  bool _busy = false;

  /// Montaña plana (dibujo 2D con todos a la vista) en vez del 3D que gira.
  bool _flat = false;

  final _sheet = DraggableScrollableController();

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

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

  Future<void> _load() async {
    try {
      final d = await widget.api.current();
      SummitLive.instance.update(d);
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

  Future<void> _guard(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<void> _claim({bool lastWeek = false}) => _guard(() async {
        final reward = await widget.api.claim(lastWeek: lastWeek);
        if (!mounted) return;
        rfSnack(context, '¡Cumbre! +${formatPasos(reward)} pasos a tu billetera');
        if (widget.buy == null) ensureWalletLoaded(context, force: true);
      });

  Future<void> _cheer(SummitClimber c) => _guard(() async {
        await widget.api.cheer(c.id);
        if (mounted) rfSnack(context, 'Le mandaste ánimo a ${c.name}');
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
            TextButton(
              key: const ValueKey('summitViewToggle'),
              onPressed: () => setState(() => _flat = !_flat),
              child: Text(_flat ? 'Ver en 3D' : 'Ver plano'),
            ),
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
          : LayoutBuilder(builder: (context, box) => box.maxWidth >= 900 ? _wide(d, box) : _narrow(d, box)),
    );
  }

  Widget _scene(SummitState d, double height, {double bottom = 0}) => _flat
      ? SummitMountainView(mountain: d.mountain, climbers: d.climbers, onTap: (c) => _showClimber(d, c), height: height)
      : SummitMountain3D(mountain: d.mountain, climbers: d.climbers, onTap: (c) => _showClimber(d, c), height: height, bottom: bottom);

  /// Celular: la montaña llena la pantalla y los detalles van en una hoja que
  /// se sube con el dedo (o tocando su borde).
  Widget _narrow(SummitState d, BoxConstraints box) {
    final h = box.maxHeight;
    final text = MediaQuery.textScalerOf(context).scale(16) / 16;
    // Con un premio por cobrar se ve su botón sin subir la hoja.
    final prize = d.lastWeek != null || d.canClaim;
    final peek = ((prize ? 300 : 142) * text).clamp(0.0, h * (prize ? 0.55 : 0.45)) / h;
    const under = 16.0; // la montaña sigue por debajo de las esquinas de la hoja
    return Stack(children: [
      Positioned(left: 0, right: 0, top: 0, height: h * (1 - peek) + under, child: _scene(d, h * (1 - peek) + under, bottom: under)),
      DraggableScrollableSheet(
        controller: _sheet,
        minChildSize: peek,
        initialChildSize: peek,
        maxChildSize: 0.95,
        snap: true,
        builder: (context, scroll) => Material(
          color: AppTheme.background,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: const BorderRadius.vertical(top: Radius.circular(16)), side: BorderSide(color: AppTheme.border)),
          child: ListView(controller: scroll, padding: const EdgeInsets.only(bottom: 32), children: [
            Semantics(
              button: true,
              label: 'Ver los detalles de la expedición',
              child: InkWell(
                key: const ValueKey('summitDetails'),
                onTap: () => _toggleSheet(peek),
                child: SizedBox(
                  height: 28,
                  child: Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: AppTheme.borderStrong, borderRadius: BorderRadius.circular(3)))),
                ),
              ),
            ),
            ..._details(d),
          ]),
        ),
      ),
    ]);
  }

  void _toggleSheet(double peek) {
    if (!_sheet.isAttached) return;
    final to = _sheet.size > peek + 0.05 ? peek : 0.95;
    if (MediaQuery.disableAnimationsOf(context)) return _sheet.jumpTo(to);
    _sheet.animateTo(to, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  /// Pantalla ancha: la montaña a la izquierda y los detalles a la derecha.
  Widget _wide(SummitState d, BoxConstraints box) => Row(children: [
        Expanded(child: _scene(d, box.maxHeight)),
        SizedBox(
          width: 420,
          child: RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 32), children: _details(d))),
        ),
      ]);

  List<Widget> _details(SummitState d) => [
        _header(d),
        if (d.lastWeek != null) _lastWeekCard(d.lastWeek!),
        if (d.canClaim || d.claimed) _summitCard(d),
        if (d.me != null) _status(d, d.me!),
        for (final w in d.warnings) _warning(w),
        if (d.rival != null) _rivalCard(d.rival!),
        if (d.gear.isNotEmpty) ...[
          const SectionLabel('Equipo para esta expedición'),
          RowGroup(children: [for (final g in d.gear) _gearRow(g)]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              'El equipo no te hace más fuerte: te deja pasar el tramo. Sin él igual subes, pero a la mitad.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
          ),
        ],
        SectionLabel(
          'Quiénes suben · ${d.climbers.length}',
          trailing: TextButton(key: const ValueKey('summitReload'), onPressed: _load, child: const Text('Actualizar')),
        ),
        RowGroup(children: [for (final c in d.climbers) _climberRow(d, c)]),
        if (d.cheers.isNotEmpty) ...[
          const SectionLabel('Te animaron esta semana'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(d.cheers.toSet().join(' · '), key: const ValueKey('summitCheers'), style: AppTheme.bodyMedium),
          ),
        ],
        if (d.next != null) _nextWeek(d.next!),
      ];

  /// Lo que se ve sin subir la hoja: qué montaña es, cuánto llevas y cuánto falta.
  Widget _header(SummitState d) {
    final m = d.mountain;
    final me = d.me;
    final left = d.daysLeft <= 1 ? 'Último día' : 'Quedan ${d.daysLeft} días';
    final String line;
    if (me == null) {
      line = 'Cumbre a ${summitMeters(m.summitM)} m';
    } else if (me.summited) {
      line = '¡Hiciste cumbre! ${summitMeters(m.summitM)} m';
    } else {
      line = 'Vas al ${(me.frac * 100).floor()} %. Te faltan ${summitMeters(m.summitM - me.altitudeM)} m para la cima.';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${m.place.toUpperCase()} · ${left.toUpperCase()}', style: AppTheme.labelLarge),
        const SizedBox(height: 4),
        Text(m.expedition, key: const ValueKey('summitName'), style: AppTheme.headlineLarge),
        const SizedBox(height: 4),
        Text(line, key: const ValueKey('summitLeft'), style: AppTheme.bodyLarge),
        if (me != null) ...[
          const SizedBox(height: 10),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: me.frac.clamp(0.0, 1.0)),
            duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 1400),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, color: AppTheme.primary, borderRadius: BorderRadius.circular(AppTheme.radius)),
          ),
        ],
      ]),
    );
  }

  String _zoneLabel(SummitState d, String kind) =>
      d.mountain.zones.where((z) => z.kind == kind).map((z) => z.label).firstOrNull ?? 'Base';

  Widget _status(SummitState d, SummitClimber me) {
    final pct = (d.todayFilled * 100).round();
    final String today;
    if (me.summited) {
      today = 'Hiciste cumbre. Tu bandera se queda arriba hasta el lunes.';
    } else if (pct >= 100) {
      today = 'Hoy ya subiste todo lo que se puede en un día. Mañana, otro tramo.';
    } else if (pct == 0) {
      today = d.restLeft > 0
          ? 'Hoy aún no subes. Te quedan ${d.restLeft} ${d.restLeft == 1 ? 'día' : 'días'} de descanso sin bajar.'
          : 'Hoy aún no subes. Cualquier actividad cuenta: pasos, correr, gimnasio…';
    } else {
      today = 'Hoy llevas el $pct % de lo que se puede subir en un día.';
    }
    return Container(
      key: const ValueKey('summitStatus'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: StatBlock(label: 'Altitud', value: summitMeters(me.altitudeM), unit: 'm')),
          Expanded(child: StatBlock(label: 'Tramo', value: me.summited ? 'Cumbre' : _zoneLabel(d, me.zone))),
          Expanded(child: StatBlock(label: 'Puesto', value: '${me.position}', unit: 'de ${d.climbers.length}')),
        ]),
        const SizedBox(height: 14),
        RfProgressBar(percent: me.summited ? 100 : pct.toDouble(), color: AppTheme.primary),
        const SizedBox(height: 8),
        Text(today, style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
      ]),
    );
  }

  Widget _warning(SummitWarning w) {
    final color = w.kind == 'fatigue' ? AppTheme.error : AppTheme.gold;
    final gear = w.gear == null ? null : _data?.gear.where((g) => g.id == w.gear).firstOrNull;
    return Container(
      key: ValueKey('summitWarning_${w.kind}'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.panel(borderColor: color),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.warning_amber_rounded, color: color, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(w.text, style: AppTheme.bodyMedium),
            if (gear != null && !gear.owned) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('summitWarningBuy'),
                onPressed: () => _buy(gear),
                child: Text('Conseguir ${gear.name.toLowerCase()} · ${formatPasos(gear.price)} pasos'),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _summitCard(SummitState d) {
    return Container(
      key: const ValueKey('summitClaimCard'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(borderColor: AppTheme.tertiary),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cumbre de ${d.mountain.name}', style: AppTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          d.claimed
              ? 'Premio cobrado: ${formatPasos(d.reward)} pasos. El lunes empieza otra expedición.'
              : 'Llegaste arriba. Cobra tus ${formatPasos(d.reward)} pasos.',
          style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
        ),
        if (d.canClaim) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('summitClaim'),
            onPressed: _busy ? null : () => _claim(),
            icon: const Icon(Icons.flag),
            label: const Text('Plantar bandera y cobrar'),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('summitShare'),
          onPressed: () => pushScreen(context, SummitShareScreen(data: d)),
          icon: const Icon(Icons.ios_share, size: 18),
          label: const Text('Compartir mi cumbre'),
        ),
      ]),
    );
  }

  /// Premio de la semana pasada que no llegó a cobrar.
  Widget _lastWeekCard(SummitPending p) {
    return Container(
      key: const ValueKey('summitLastWeek'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(borderColor: AppTheme.tertiary),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('La semana pasada hiciste cumbre en ${p.mountain}', style: AppTheme.titleMedium),
        const SizedBox(height: 4),
        Text('Te quedó sin cobrar el premio de ${formatPasos(p.reward)} pasos.', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('summitClaimLast'),
          onPressed: _busy ? null : () => _claim(lastWeek: true),
          icon: const Icon(Icons.flag),
          label: const Text('Cobrar'),
        ),
      ]),
    );
  }

  Widget _rivalCard(SummitRival r) {
    return Container(
      key: const ValueKey('summitRival'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('JUSTO ARRIBA DE TI', style: AppTheme.labelLarge),
        const SizedBox(height: 6),
        Text('${r.name}, a ${summitMeters(r.gapM)} m', style: AppTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Cada duelo que ganas te da un empujón extra en la expedición. Nadie baja por perder.',
          style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('summitDuel'),
          onPressed: () => pushScreen(context, const DuelsScreen()).then((_) => _load()),
          icon: const Icon(Icons.sports_mma_outlined),
          label: const Text('Ir a un duelo'),
        ),
      ]),
    );
  }

  Widget _gearRow(SummitGear g) {
    return NavRow(
      key: ValueKey('summitGear_${g.id}'),
      icon: _gearIcons[g.id] ?? Icons.backpack_outlined,
      iconColor: g.neededNow ? AppTheme.gold : null,
      title: g.name,
      subtitle: g.owned ? '${g.description} · lo llevas puesto' : g.description,
      onTap: g.owned ? () {} : () => _buy(g),
      trailing: g.owned
          ? Icon(Icons.check, size: 20, color: AppTheme.tertiary)
          : Text('${formatPasos(g.price)} pasos', style: AppTheme.mono(size: 12, color: AppTheme.gold)),
    );
  }

  String _statusOf(SummitState d, SummitClimber c) {
    if (c.summited) return 'En la cumbre';
    final where = '${summitMeters(c.altitudeM)} m · ${_zoneLabel(d, c.zone).toLowerCase()}';
    if (c.fatigued) return '$where · cansado, bajando';
    if (c.suffering) return '$where · sin equipo, sube lento';
    return where;
  }

  Widget _climberRow(SummitState d, SummitClimber c) {
    return InkWell(
      key: ValueKey('summitRow_${c.id}'),
      onTap: () => _showClimber(d, c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          SizedBox(width: 22, child: Text('${c.position}', style: AppTheme.mono(size: 12, color: AppTheme.grey))),
          ClimberAvatar(look: c.look, height: 34, headOnly: true, mood: summitMood(c)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.isMe ? '${c.name} (tú)' : c.name, style: AppTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(_statusOf(d, c), style: AppTheme.bodySmall.copyWith(color: AppTheme.grey), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (c.summited) Icon(Icons.flag, size: 18, color: AppTheme.tertiary),
        ]),
      ),
    );
  }

  Widget _nextWeek(SummitMountain next) {
    final pieces = next.gear.map((g) => g.owned ? '${g.name} ✓' : g.name).join(', ');
    return Padding(
      key: const ValueKey('summitNext'),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('LA PRÓXIMA SEMANA', style: AppTheme.labelLarge),
        const SizedBox(height: 6),
        Text('${next.name} · ${next.kindName.toLowerCase()} en ${next.place}', style: AppTheme.titleMedium),
        if (pieces.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Lleva: $pieces', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
        ],
      ]),
    );
  }

  // ───── Hojas ─────

  void _showClimber(SummitState d, SummitClimber c) {
    final needed = {for (final z in d.mountain.zones) if (z.gear != null) z.gear!.id};
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: ClimberAvatar3D(
                look: c.look,
                stage: c.stage,
                height: 190,
                gear: c.gear.where(needed.contains).toSet(),
                mood: summitMood(c),
                flag: c.summited,
              ),
            ),
            const SizedBox(height: 12),
            Text(c.isMe ? '${c.name} (tú)' : c.name, key: const ValueKey('climberSheetName'), textAlign: TextAlign.center, style: AppTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Nivel ${c.level} · ${_statusOf(d, c)}',
              textAlign: TextAlign.center,
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
            const SizedBox(height: 4),
            Text(
              '${c.activeDays} de los últimos 28 días con actividad · puesto ${c.position}',
              textAlign: TextAlign.center,
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
            if (!c.isMe) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('climberCheer'),
                onPressed: c.cheeredByMe
                    ? null
                    : () {
                        Navigator.pop(sheet);
                        _cheer(c);
                      },
                icon: const Icon(Icons.campaign_outlined),
                label: Text(c.cheeredByMe ? 'Ya lo animaste hoy' : 'Animar'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('climberChallenge'),
                onPressed: () {
                  Navigator.pop(sheet);
                  pushScreen(context, c.isFriend ? ArenaCreateScreen(friendId: c.id) : const DuelsScreen()).then((_) => _load());
                },
                icon: Icon(c.isFriend ? Icons.flag_outlined : Icons.sports_mma_outlined),
                label: Text(c.isFriend ? 'Retar' : 'Duelo de tu liga'),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  void _showRules(SummitState d) {
    int pct(String key, int fallback) => (((d.rules[key] as num?)?.toDouble() ?? fallback / 100) * 100).round();
    final rest = (d.rules['restDays'] as num?)?.toInt() ?? 2;
    final maxDuels = (d.rules['maxDuelBonus'] as num?)?.toInt() ?? 5;
    final lines = <String>[
      'Cada lunes empieza una expedición a otra montaña del Perú. Subes con lo que entrenas: pasos, correr, trail, bici, natación, gimnasio y pruebas.',
      'Un día sube como mucho el ${pct('dayCap', 20)} % de la montaña: la cumbre pide constancia (unos 5 días), no un solo día enorme.',
      'Cada tramo pide una pieza. Con ella subes normal; sin ella subes al ${pct('noGearFactor', 50)} % y tu avatar lo pasa mal. Nunca te hace más rápido.',
      'Puedes descansar $rest días seguidos. Desde el siguiente, tu avatar se cansa y baja un ${pct('slide', 4)} % al día, pero nunca por debajo del último campamento.',
      'Cada duelo ganado te da un ${pct('duelBonus', 3)} % extra (hasta $maxDuels por semana). Perder no te baja.',
      'Todos pueden hacer cumbre: quien llega planta su bandera y cobra ${formatPasos(d.reward > 0 ? d.reward : (d.rules['reward'] as num?)?.toInt() ?? 0)} pasos.',
      'El cuerpo de tu avatar sigue tus últimos 28 días: más días activos, más en forma.',
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('¿Cómo funciona La Expedición?', style: AppTheme.titleLarge),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(l, style: AppTheme.bodyMedium),
              ),
          ]),
        ),
      ),
    );
  }
}
