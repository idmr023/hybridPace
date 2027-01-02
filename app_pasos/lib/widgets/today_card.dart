import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../models/app_features.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/gym_provider.dart';
import '../screens/gym/routine_detail_screen.dart';
import '../screens/main_shell.dart';
import '../screens/run_features/plan_screen.dart';
import '../screens/tracking/live_hub_screen.dart';
import '../screens/training/training_log_screen.dart';
import '../services/coach_reminders.dart';
import '../services/sport_choice.dart';
import '../services/summit_live.dart';
import '../services/today_live.dart';
import '../utils/day_exercises.dart';
import '../utils/summit_text.dart';
import '../utils/today_text.dart';
import 'coach_avatar.dart';
import 'day_exercises.dart';
import 'motion.dart';
import 'ui_kit.dart';

/// Lo primero de Inicio: qué te toca hoy y un botón para empezar. Después
/// pregunta cómo te fue y dice qué viene. Ver docs/INICIO.md.
class TodayCard extends StatefulWidget {
  const TodayCard({super.key});

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> {
  final _live = TodayLive.instance;
  bool _busy = false;

  /// Tocó «Ya lo hice»: falta decir cómo te fue.
  bool _asking = false;

  Future<bool> _try(Future<void> Function() action, String error) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action();
      _afterAnswer();
      return true;
    } catch (e) {
      debugPrint('[TodayCard] $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Los avisos del teléfono y el chat del coach se ponen al día.
  void _afterAnswer() {
    CoachAvatarStyle.load().then((s) => CoachReminders.instance.sync(coachName: s.name));
    if (mounted) context.read<ChatProvider?>()?.loadHistory();
  }

  static const _noNet = 'No se pudo guardar. Revisa tu internet y prueba otra vez.';

  Future<void> _feel(int feeling) async {
    HapticFeedback.mediumImpact();
    final ok = await _try(() => _live.answer({'status': 'done', 'feeling': feeling}), _noNet);
    if (ok && mounted) setState(() => _asking = false);
  }

  Future<void> _undo() async {
    await _try(_live.undo, _noNet);
    if (mounted) setState(() => _asking = false);
  }

  /// Abre una pantalla y al volver se pone al día.
  Future<void> _go(Widget screen) async {
    await pushScreen(context, screen);
    _live.refresh();
    SummitLive.instance.refresh();
  }

  void _run() {
    // El plan es de correr: si estaba elegida la bici, pasa a correr.
    final sport = SportChoice.instance.value;
    if (sport != 'run' && sport != 'trail') SportChoice.instance.set('run');
    LiveHubScreen.startRequest.value = true;
    MainShellScope.of(context)?.goToTab(MainShell.tabLive);
  }

  Future<void> _gym([String? name]) async {
    final gym = context.read<GymProvider>();
    if (name != null) {
      if (gym.routines.isEmpty) {
        setState(() => _busy = true);
        await gym.loadRoutines();
        if (!mounted) return;
        setState(() => _busy = false);
      }
      final plain = name.trim().toLowerCase();
      final routine = gym.routines.where((r) => r.name.trim().toLowerCase() == plain).firstOrNull;
      if (routine != null) return _go(RoutineDetailScreen(routine: routine));
    }
    MainShellScope.of(context)?.goToTab(MainShell.tabGym);
  }

  void _start(Map planned) {
    switch (planned['kind']) {
      case 'run':
        _run();
      case 'gym':
        _gym('${planned['gym'] ?? ''}');
      default:
        MainShellScope.of(context)?.goToTab(MainShell.tabRun);
    }
  }

  Future<void> _cannot(Map card) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radius))),
      builder: (_) => _CannotSheet(canMove: card['moveTo'] != null && card['sessionId'] != null),
    );
    if (choice == null || !mounted) return;
    if (choice != 'move') {
      await _try(() => _live.answer({'status': 'skipped', 'reason': choice}), _noNet);
      return;
    }
    final id = '${card['sessionId']}';
    final from = '${_live.state.value?['today']}';
    final messenger = ScaffoldMessenger.of(context);
    final ok = await _try(() => _live.move(id, '${card['moveTo']}'), 'No se pudo cambiar de día. Revisa tu internet y prueba otra vez.');
    if (!ok) return;
    messenger.showSnackBar(SnackBar(
      content: const Text('Listo, lo pasamos a mañana'),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(label: 'Deshacer', onPressed: () => _live.move(id, from).catchError((Object e) => debugPrint('[TodayCard] $e'))),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider?>()?.user;
    return ListenableBuilder(
      listenable: Listenable.merge([_live.state, _live.failed, SummitLive.instance.state]),
      builder: (context, _) {
        final d = _live.state.value;
        final failed = _live.failed.value;
        final child = d == null
            ? (failed ? _empty(user, offline: true) : const _Waiting())
            : _content(d, user);
        if (child == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: AbsorbPointer(
            absorbing: _busy,
            child: Semantics(
              liveRegion: true,
              container: true,
              child: AnimatedSize(
                duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: Appear(key: ValueKey('${d == null}-$_asking-${d == null ? '' : todayView(d)}'), child: child),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget? _content(Map<String, dynamic> d, User? user) {
    final planned = (d['planned'] as Map?) ?? const {};
    final card = (d['card'] as Map?) ?? const {};
    final next = nextWords(card['next'] as Map?, DateTime.now());
    var view = todayView(d);
    if (_asking && (view == TodayView.start || view == TodayView.rest)) view = TodayView.how;
    switch (view) {
      case TodayView.start:
        return _startCard(planned, card);
      case TodayView.how:
        return _howCard(d, planned);
      case TodayView.done:
        final gym = card['gymDone'] == true ? null : alsoGym(planned);
        final noRun = planned['kind'] == 'run' && (d['runs'] as List? ?? const []).isEmpty;
        return _Plain(
          icon: Icons.check_circle,
          color: AppTheme.tertiary,
          title: gym == null ? 'Listo por hoy' : (planned['kind'] == 'run' ? 'Carrera lista' : 'Ya hiciste la mitad'),
          text: '${d['bubble'] ?? ''}',
          next: next,
          actions: [
            if (gym != null) ('Ahora, ${gym[0].toLowerCase()}${gym.substring(1)}', () => _gym('${planned['gym']}')),
            if (noRun) ('Anotar mis km para la expedición', () => _go(TrainingLogScreen(sport: SportChoice.instance.value == 'trail' ? 'trail' : 'run'))),
          ],
          small: ('Cambiar respuesta', _undo),
        );
      case TodayView.skipped:
        return _Plain(icon: Icons.event_available, color: AppTheme.secondary, title: 'Hoy lo dejamos ir', text: '${d['bubble'] ?? ''}', next: next, small: ('Cambiar respuesta', _undo));
      case TodayView.rest:
        final answered = card['status'] != null;
        return _Plain(
          icon: Icons.bedtime_outlined,
          color: AppTheme.info,
          title: 'Hoy descansas',
          text: 'Descansar también es parte de entrenar.',
          next: next,
          small: answered ? ('Cambiar respuesta', _undo) : ('Igual entrené', () => setState(() => _asking = true)),
          link: d['hasPlan'] == true ? ('Ver mi plan', () => _go(const PlanScreen())) : null,
        );
      case TodayView.recover:
        return _Plain(
          icon: Icons.healing_outlined,
          color: AppTheme.gold,
          title: 'Esta semana, a recuperarse',
          text: '${d['bubble'] ?? ''}',
          actions: [('Contarle al coach cómo estoy', () => MainShellScope.of(context)?.goToTab(MainShell.tabCoach))],
        );
      case TodayView.empty:
        return _empty(user, hasPlan: d['hasPlan'] == true);
    }
  }

  /// Lo de hoy, tranquilo: la tarjeta es un panel y solo el botón lleva color.
  /// **Si tocan correr y gimnasio, salen los dos** y se empieza por cualquiera.
  Widget _startCard(Map planned, Map card) {
    final routines = routinesIn(card['runRoutines']);
    final detail = todayDetail({...planned, 'description': dayNotes(planned['description']?.toString(), routines)}, minutes: (card['minutes'] as num?)?.toInt());
    final gym = alsoGym(planned);
    final gymDone = card['gymDone'] == true;
    final both = gym != null && !gymDone;
    final run = planned['kind'] == 'run';
    final climb = climbPromise(SummitLive.instance.state.value, planned, gymDone: gymDone);
    final body = AppTheme.bodyLarge.copyWith(fontSize: 16);
    final quiet = TextButton.styleFrom(
      foregroundColor: AppTheme.white,
      minimumSize: _bigText(context) ? const Size.fromHeight(48) : const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      textStyle: _buttonText(15.5),
    );
    final done = TextButton(key: const ValueKey('today-done'), style: quiet, onPressed: () => setState(() => _asking = true), child: Text(gym != null && run ? 'Ya corrí' : 'Ya lo hice', textAlign: TextAlign.center));
    final cannot = TextButton(key: const ValueKey('today-cannot'), style: quiet, onPressed: () => _cannot(card), child: const Text('Hoy no puedo', textAlign: TextAlign.center));
    final plan = planned['source'] != 'plan'
        ? null
        : TextButton(key: const ValueKey('home-plan'), style: quiet, onPressed: () => _go(const PlanScreen()), child: const Text('Ver mi plan', textAlign: TextAlign.center));
    final icon = switch (planned['kind']) { 'run' => Icons.directions_run, 'gym' => Icons.fitness_center, _ => Icons.sports_score };
    final more = [done, cannot, if (plan != null) plan];
    Widget badge(IconData icon, Color color) => Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: AppTheme.corners),
          child: Icon(icon, size: 26, color: color),
        );
    final headline = Semantics(header: true, child: Text(todayHeadline(planned), style: AppTheme.headlineLarge.copyWith(fontSize: 22)));
    final label = Text(gym == null ? 'Hoy te toca' : 'Hoy te tocan dos', style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey, fontWeight: FontWeight.w600));
    Widget start(String text, VoidCallback onTap, {required Key key, bool main = true}) => PressScale(
          child: FilledButton(
            key: key,
            style: FilledButton.styleFrom(
              backgroundColor: main ? AppTheme.primary : AppTheme.surfaceAlt,
              foregroundColor: main ? AppTheme.inkOn(AppTheme.primary) : AppTheme.white,
              side: main ? null : BorderSide(color: AppTheme.primary),
              minimumSize: const Size.fromHeight(52),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: _buttonText(18),
            ),
            onPressed: onTap,
            child: _busy && main ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.inkOn(AppTheme.primary))) : Text(text, textAlign: TextAlign.center),
          ),
        );
    final first = start(both ? (run ? 'Correr' : 'Empezar') : 'Empezar', () => _start(planned), key: const ValueKey('today-go'));
    final second = both ? start('Gimnasio', () => _gym('${planned['gym']}'), key: const ValueKey('today-go-gym'), main: false) : null;
    final promise = <Widget>[
      if (climb != null) ...[
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.terrain, size: 20, color: AppTheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(climb, key: const ValueKey('today-climb'), style: body)),
        ]),
      ],
    ];
    return Container(
      key: const ValueKey('today-start'),
      decoration: AppTheme.panel(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (gym != null) ...[label, const SizedBox(height: 10)],
        Row(crossAxisAlignment: gym == null ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          if (!_bigText(context)) ...[badge(icon, AppTheme.primary), const SizedBox(width: 14)],
          Expanded(child: gym != null ? headline : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, const SizedBox(height: 2), headline])),
        ]),
        if (detail.isNotEmpty) ...[const SizedBox(height: 10), Text(detail, maxLines: 4, overflow: TextOverflow.ellipsis, style: body)],
        if (routines.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('today-exercises'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4), textStyle: _buttonText(16)),
              onPressed: () => showDayExercises(context, routines),
              icon: const Icon(Icons.format_list_numbered, size: 22),
              label: Text(exercisesButton(routines)),
            ),
          ),
        if (gym != null) ...[
          const SizedBox(height: 14),
          Row(key: const ValueKey('today-gym'), children: [
            if (!_bigText(context)) ...[badge(gymDone ? Icons.check : Icons.fitness_center, gymDone ? AppTheme.tertiary : AppTheme.primary), const SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(gym, style: AppTheme.headlineLarge.copyWith(fontSize: 22))),
                if (gymDone) Text('Ya lo hiciste', style: AppTheme.bodyMedium.copyWith(color: AppTheme.tertiary, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ],
        if (!both) ...promise,
        const SizedBox(height: 14),
        if (second == null)
          first
        else if (_bigText(context)) ...[first, const SizedBox(height: 10), second]
        else
          Row(children: [Expanded(child: first), const SizedBox(width: 10), Expanded(child: second)]),
        if (both) ...promise, // con dos entrenos, primero los botones: así se ven sin deslizar
        const SizedBox(height: 2),
        if (_bigText(context)) ...more else Wrap(spacing: 18, alignment: plan == null ? WrapAlignment.start : WrapAlignment.spaceBetween, children: more), // a la derecha flota el coach
      ]),
    );
  }

  Widget _howCard(Map d, Map planned) {
    final runs = (d['runs'] as List? ?? const []).cast<Map>();
    final km = runs.fold<num>(0, (a, r) => a + ((r['km'] as num?) ?? 0));
    final seen = !_asking && km > 0 ? 'Vimos tu carrera de ${kmWords({'km': (km * 10).round() / 10})}.' : null;
    Widget face(String label, IconData icon, int feeling) => OutlinedButton(
          key: ValueKey('today-feel-$feeling'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(104), padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12), textStyle: _buttonText(16)),
          onPressed: () => _feel(feeling),
          child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 40, color: AppTheme.primary), const SizedBox(height: 8), Text(label, textAlign: TextAlign.center)]),
        );
    return Container(
      key: const ValueKey('today-how'),
      decoration: AppTheme.panel(borderColor: AppTheme.primary),
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (seen != null) ...[Text(seen, style: AppTheme.bodyLarge.copyWith(fontSize: 17)), const SizedBox(height: 4)],
        Semantics(header: true, child: Text('¿Cómo te fue?', style: AppTheme.displayMedium)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: face('Mal', Icons.sentiment_dissatisfied_outlined, 2)),
          const SizedBox(width: 10),
          Expanded(child: face('Normal', Icons.sentiment_neutral_outlined, 3)),
          const SizedBox(width: 10),
          Expanded(child: face('Bien', Icons.sentiment_satisfied_alt_outlined, 4)),
        ]),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 14), child: LinearProgressIndicator(minHeight: 3)),
        if (_asking) ...[
          const SizedBox(height: 8),
          TextButton(style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), textStyle: _buttonText(16)), onPressed: () => setState(() => _asking = false), child: const Text('Volver')),
        ],
      ]),
    );
  }

  /// Sin plan (o sin internet): elegir qué hacer. null si la cuenta no entrena.
  Widget? _empty(User? user, {bool offline = false, bool hasPlan = false}) {
    final live = SportChoice.live(user).isNotEmpty;
    final gym = user?.uses(AppFeature.gym) ?? true;
    final runs = (user?.uses(AppFeature.run) ?? true) || (user?.uses(AppFeature.trail) ?? true);
    if (!live && !gym) return null;
    return _Plain(
      key: const ValueKey('today-empty'),
      title: '¿Qué quieres hacer hoy?',
      text: offline ? 'No pudimos ver qué te toca hoy. Revisa tu internet.' : (runs && !hasPlan ? 'Si armas un plan, cada día te decimos qué toca.' : ''),
      actions: [
        if (live) (runs ? 'Salir a correr' : 'Salir en bici', () {
          if (runs) return _run();
          LiveHubScreen.startRequest.value = true;
          MainShellScope.of(context)?.goToTab(MainShell.tabLive);
        }),
        if (gym) ('Ir al gimnasio', () => _gym()),
      ],
      small: offline ? ('Reintentar', _live.refresh) : (runs && !hasPlan ? ('Armar mi plan', () => _go(const PlanScreen())) : null),
    );
  }
}

TextStyle _buttonText(double size) => TextStyle(fontFamily: AppTheme.fontFamily, fontSize: size, fontWeight: FontWeight.w700);

/// Con la letra del celular muy grande, lo que iba en fila pasa a columna.
bool _bigText(BuildContext context) => MediaQuery.textScalerOf(context).scale(16) > 21 || MediaQuery.sizeOf(context).width < 340;

/// Tarjeta tranquila: título, texto, qué viene y qué se puede hacer.
class _Plain extends StatelessWidget {
  final IconData? icon;
  final Color? color;
  final String title;
  final String text;
  final String? next;
  final List<(String, VoidCallback)> actions;
  final (String, VoidCallback)? small;
  final (String, VoidCallback)? link;
  const _Plain({super.key, this.icon, this.color, required this.title, required this.text, this.next, this.actions = const [], this.small, this.link});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Container(
      decoration: AppTheme.panel(borderColor: color),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (icon != null) ...[
            TweenAnimationBuilder<double>(
              key: ValueKey(icon),
              tween: Tween(begin: still ? 1 : 0.4, end: 1),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Icon(icon, size: 32, color: color),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(child: Semantics(header: true, child: Text(title, style: AppTheme.headlineLarge.copyWith(fontSize: 26)))),
        ]),
        if (text.isNotEmpty) ...[const SizedBox(height: 8), Text(text, style: AppTheme.bodyLarge.copyWith(fontSize: 17))],
        if (next != null) ...[const SizedBox(height: 10), Text(next!, style: AppTheme.bodyLarge.copyWith(fontSize: 17, color: AppTheme.white, fontWeight: FontWeight.w600))],
        for (final (i, a) in actions.indexed) ...[
          SizedBox(height: i == 0 ? 16 : 10),
          i == 0
              ? FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: AppTheme.inkOn(AppTheme.primary),
                    minimumSize: const Size.fromHeight(56),
                    textStyle: _buttonText(18),
                  ),
                  onPressed: a.$2,
                  child: Text(a.$1, textAlign: TextAlign.center),
                )
              : OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: _buttonText(18)), onPressed: a.$2, child: Text(a.$1, textAlign: TextAlign.center)),
        ],
        if (small != null || link != null) ...[
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.spaceBetween, spacing: 16, children: [
            for (final s in [link, small])
              if (s != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppTheme.white, minimumSize: const Size(48, 48), padding: EdgeInsets.zero, textStyle: _buttonText(16)),
                  onPressed: s.$2,
                  child: Text(s.$1, style: const TextStyle(decoration: TextDecoration.underline)),
                ),
          ]),
        ] else
          const SizedBox(height: 8),
      ]),
    );
  }
}

/// Mientras responde el servidor (la primera vez del día puede tardar).
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('today-waiting'),
      constraints: const BoxConstraints(minHeight: 200),
      decoration: AppTheme.panel(),
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Viendo qué te toca hoy', style: AppTheme.headlineMedium),
        const SizedBox(height: 16),
        const LinearProgressIndicator(minHeight: 3),
      ]),
    );
  }
}

/// «Hoy no puedo»: pasarlo a mañana (si se puede) o decir por qué no.
/// Devuelve 'move' o el motivo que espera el servidor.
class _CannotSheet extends StatelessWidget {
  final bool canMove;
  const _CannotSheet({required this.canMove});

  static const _reasons = [
    ('time', 'No tengo tiempo', Icons.schedule),
    ('tired', 'Siento cansancio', Icons.battery_2_bar),
    ('pain', 'Me duele algo', Icons.healing_outlined),
    ('sick', 'Estoy mal de salud', Icons.sick_outlined),
    ('weather', 'El clima no ayuda', Icons.umbrella_outlined),
    ('other', 'Otra cosa', Icons.more_horiz),
  ];

  @override
  Widget build(BuildContext context) {
    Widget reason((String, String, IconData) r) => OutlinedButton(
          key: ValueKey('cannot-${r.$1}'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), textStyle: _buttonText(16), alignment: Alignment.centerLeft),
          onPressed: () => Navigator.pop(context, r.$1),
          child: Row(children: [Icon(r.$3, size: 22, color: AppTheme.primary), const SizedBox(width: 10), Expanded(child: Text(r.$2))]),
        );
    final columns = _bigText(context) ? 1 : 2;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(canMove ? '¿Qué hacemos?' : '¿Qué pasó?', style: AppTheme.headlineLarge),
          const SizedBox(height: 14),
          if (canMove) ...[
            FilledButton(
              key: const ValueKey('cannot-move'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.inkOn(AppTheme.primary),
                minimumSize: const Size.fromHeight(60),
                textStyle: _buttonText(18),
              ),
              onPressed: () => Navigator.pop(context, 'move'),
              child: const Text('Pasarlo a mañana'),
            ),
            const SizedBox(height: 20),
            Text('O hoy no lo hago, porque…', style: AppTheme.titleLarge),
            const SizedBox(height: 10),
          ],
          for (var i = 0; i < _reasons.length; i += columns) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(children: [
              for (var j = i; j < i + columns; j++) ...[if (j > i) const SizedBox(width: 10), Expanded(child: reason(_reasons[j]))],
            ]),
          ],
        ]),
      ),
    );
  }
}
