import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/theme.dart';
import '../data/peru_locations.dart';
import '../models/app_features.dart';
import '../models/climber_look.dart';
import '../providers/auth_provider.dart';
import '../services/club_directory.dart';
import '../services/run_features_api.dart';
import '../widgets/climber_avatar.dart';
import '../widgets/club_picker.dart';
import '../widgets/feature_tile.dart';
import '../widgets/neon_button.dart';
import 'coach_entry.dart';
import 'main_shell.dart';

/// Crear cuenta en ocho pantallas cortas: nombre y edad, dónde vives,
/// contacto, acceso (correo y contraseña), cuerpo, entrenamiento, cómo corres
/// (por tu cuenta o con un team running = «modo club») y para qué vas a usar
/// la app. Lo último decide qué funciones se ven en la cuenta ([AppFeature]);
/// ambas cosas se cambian luego en Menú → Mi cuenta.
///
/// La cuenta se crea al final, con una sola petición. Los campos de todas las
/// pantallas siguen montados (ocultos) dentro de un único [AutofillGroup]:
/// así, al terminar, el gestor de contraseñas ofrece guardar correo y clave.
class RegisterScreen extends StatefulWidget {
  /// Registro desde "Soy coach": la cuenta nace como coach (Sprint 10).
  final bool coach;

  /// Solo para tests; por defecto crea la cuenta en el servidor. Recibe el
  /// cuerpo de `POST /auth/register`, los días por semana y el team elegido
  /// (null = por mi cuenta). Devuelve el mensaje de error, o null si salió bien.
  final Future<String?> Function(Map<String, dynamic> body, int days, ClubChoice? club)? submit;

  /// Clubes que se pueden elegir (solo se cambia en tests).
  final ClubDirectory directory;

  /// Solo para tests; por defecto reemplaza todo por [MainShell].
  final void Function(int tab)? onDone;

  const RegisterScreen({super.key, this.coach = false, this.submit, this.onDone, this.directory = const ClubDirectory()});

  static const stepCount = 8;

  /// Pantalla «¿Para qué vas a usar la app?».
  static const stepFeatures = 6;

  /// Pantalla «¿Cómo corres?» (con o sin team): solo si eligió correr o trail.
  static const stepRunMode = 7;

  /// Pantalla del correo y la contraseña (a ella se vuelve si el correo ya existe).
  static const stepAccess = 3;

  /// Pestaña donde empieza la cuenta según lo que eligió usar.
  static int tabFor(Iterable<String> features) {
    if (AppFeature.sports.any(features.contains)) return MainShell.tabRun;
    if (features.contains(AppFeature.gym)) return MainShell.tabGym;
    return MainShell.tabHome;
  }

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with SingleTickerProviderStateMixin {
  static const _avatars = [
    ('runner', Icons.directions_run, 'Runner'),
    ('fire', Icons.local_fire_department, 'Fuego'),
    ('star', Icons.star, 'Estrella'),
    ('crown', Icons.emoji_events, 'Corona'),
  ];
  // Mismos valores que el objetivo de Editar perfil.
  static const _goals = [
    ('endurance', 'Mejorar mi resistencia'),
    ('lose_weight', 'Bajar de peso'),
    ('gain_muscle', 'Ganar músculo'),
    ('maintain', 'Mantenerme en forma'),
    ('general', 'Aún no lo sé'),
  ];

  final _forms = List.generate(RegisterScreen.stepCount, (_) => GlobalKey<FormState>());
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _weight = TextEditingController();
  final _height = TextEditingController();

  // Entrada de cada pantalla: fundido + un pequeño desplazamiento lateral.
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );

  int _step = 0;
  bool _forward = true;
  bool _saving = false;
  bool _obscure = true;
  String? _error;
  String _avatar = 'runner';
  ClimberLook _look = const ClimberLook();
  String? _department;
  String? _province;
  String _goal = 'general';
  int _days = 3;
  final Set<String> _features = {};

  // «¿Cómo corres?»: null = aún no elige; false = por mi cuenta; true = con un team.
  bool? _withTeam;
  ClubChoice? _club;

  /// Eligió correr o trail: entonces se pregunta si corre con un team.
  bool get _runs => _features.contains(AppFeature.run) || _features.contains(AppFeature.trail);

  /// Pantallas que tendrá su registro (sin «¿Cómo corres?» si no corre).
  int get _total => _runs ? RegisterScreen.stepCount : RegisterScreen.stepCount - 1;
  bool get _isLast => _step >= _total - 1;

  ClubChoice? get _chosenClub => _runs && _withTeam == true ? _club : null;

  @override
  void dispose() {
    _enter.dispose();
    for (final c in [_name, _age, _phone, _email, _password, _weight, _height]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _firstName => _name.text.trim().split(RegExp(r'\s+')).first;

  static double? _number(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = step > _step;
      _step = step;
      _error = null;
    });
    _enter.forward(from: 0);
  }

  void _back() {
    if (_saving) return;
    if (_step > 0) return _goTo(_step - 1);
    context.read<AuthProvider>().clearError();
    Navigator.of(context).maybePop();
  }

  void _next() {
    if (_saving || !_forms[_step].currentState!.validate()) return;
    if (!_isLast) return _goTo(_step + 1);
    _create();
  }

  Map<String, dynamic> _body() {
    final weight = _number(_weight.text);
    final height = _number(_height.text);
    return {
      'email': _email.text.trim().toLowerCase(),
      'password': _password.text,
      'displayName': _name.text.trim(),
      'age': int.parse(_age.text),
      'country': peruCountry,
      'department': _department,
      'province': _province,
      if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      if (weight != null) 'weight': weight,
      if (height != null) 'height': height,
      'goal': _goal,
      'features': AppFeature.normalize(_features),
      'accountType': widget.coach ? 'coach' : 'athlete',
      'avatar': _avatar,
      'look': _look.toJson(),
    };
  }

  /// Crea la cuenta y deja listo lo que antes preguntaba la bienvenida: el
  /// deporte con que abre la pestaña Deportes y los días por semana.
  Future<String?> _submit(Map<String, dynamic> body, int days, ClubChoice? club) async {
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    if (!await auth.register(body)) return auth.error ?? 'No se pudo crear la cuenta';
    // Ofrece guardar la cuenta nueva en Google Contraseñas / llavero.
    TextInput.finishAutofillContext();
    if (club != null) {
      // Modo club: entra al team y lo deja como club principal. Si falla, la
      // cuenta ya existe: se puede unir luego desde Perfil.
      try {
        await RunFeaturesApi.instance.post('/clubs/join', club.joinBody());
        await auth.refreshProfile();
      } catch (_) {
        messenger.showSnackBar(SnackBar(content: Text('No pudimos unirte a ${club.name}. Hazlo desde Menú → Mi gente → Clubes.')));
      }
    }
    // El color del team (o el de la marca si corre por su cuenta).
    AppTheme.apply(theme: auth.user?.theme, clubAccent: auth.user?.club?.accent);
    try {
      final sport = AppFeature.sports.where(_features.contains).firstOrNull;
      if (sport != null) await (await SharedPreferences.getInstance()).setString('sports_hub_sport', sport);
      await RunFeaturesApi.instance.put('/training/profile', {'weeklySessions': days});
    } catch (_) {
      // La cuenta ya existe: los días se ajustan luego en el perfil de entrenamiento.
    }
    return null;
  }

  Future<void> _create() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      error = await (widget.submit ?? _submit)(_body(), _days, _chosenClub);
    } catch (_) {
      error = 'No se pudo crear la cuenta. Revisa tu conexión.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      // Correo repetido o inválido: se corrige en su pantalla.
      if (error.toLowerCase().contains('correo')) _goTo(RegisterScreen.stepAccess);
      setState(() => _error = error);
      return;
    }
    // En modo club se empieza en Inicio, donde está lo del team.
    final tab = _chosenClub != null ? MainShell.tabHome : RegisterScreen.tabFor(_features);
    if (widget.onDone != null) return widget.onDone!(tab);
    if (widget.coach) return openCoachHome(context);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => MainShell(initialTab: tab)),
      (_) => false,
    );
  }

  // ── Validaciones ────────────────────────────────────────────────────────

  String? _validEmail(String? v) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch((v ?? '').trim()) ? null : 'Escribe un correo válido';

  String? _validRange(String? v, double min, double max, String unit) {
    if ((v ?? '').trim().isEmpty) return null; // opcional
    final n = _number(v!);
    return n == null || n < min || n > max ? 'Entre ${min.round()} y ${max.round()} $unit' : null;
  }

  // ── Pantallas ───────────────────────────────────────────────────────────

  (String, String) _heading(int step) => switch (step) {
        0 => ('¿Cómo te llamas?', widget.coach ? 'Vamos a crear tu cuenta de coach.' : 'Empecemos por conocerte.'),
        1 => ('${_firstName.isEmpty ? 'Y' : '$_firstName,'} ¿dónde vives?', 'Para mostrarte carreras y clubes cerca de ti.'),
        2 => ('¿Cómo te contactamos?', 'Solo para tu cuenta. No lo compartimos.'),
        3 => ('Crea tu acceso', 'Con este correo y contraseña entrarás a la app.'),
        4 => ('Tu peso y talla', 'Sirven para calcular calorías, hidratación e IMC. Puedes dejarlos en blanco.'),
        5 => ('¿Cómo quieres entrenar?', 'Con esto se arma tu semana.'),
        6 => ('¿Para qué vas a usar la app?', 'Elige solo lo que vas a usar: el resto no aparecerá.'),
        _ => ('¿Cómo corres?', 'Con un team, la app toma su color y pone primero sus salidas y su plan.'),
      };

  List<Widget> _fields(int step) => switch (step) {
        0 => [
            TextFormField(
              controller: _name,
              autofillHints: const [AutofillHints.name],
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Tu nombre', prefixIcon: Icon(Icons.badge_outlined)),
              validator: (v) {
                final n = (v ?? '').trim().length;
                return n < 2 || n > 30 ? 'Entre 2 y 30 caracteres' : null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _age,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _next(),
              decoration: const InputDecoration(labelText: 'Tu edad', suffixText: 'años', prefixIcon: Icon(Icons.cake_outlined)),
              validator: (v) {
                final age = int.tryParse(v ?? '');
                return age == null || age < 13 || age > 100 ? 'Entre 13 y 100 años' : null;
              },
            ),
            const SizedBox(height: 24),
            Text('Crea tu avatar', style: AppTheme.labelLarge),
            const SizedBox(height: 4),
            Text('Con él subes la montaña de cada semana. Se pone más en forma cuando entrenas.', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
            const SizedBox(height: 12),
            ClimberLookPicker(look: _look, onChanged: (l) => setState(() => _look = l)),
            const SizedBox(height: 24),
            Text('Y una insignia', style: AppTheme.labelLarge),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (id, icon, label) in _avatars)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Semantics(
                      button: true,
                      selected: _avatar == id,
                      label: 'Avatar $label',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _avatar = id),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: _avatar == id ? AppTheme.primary : Colors.transparent, width: 2),
                          ),
                          child: CircleAvatar(
                            radius: 24,
                            backgroundColor: _avatar == id ? AppTheme.primary.withValues(alpha: 0.2) : AppTheme.surfaceAlt,
                            child: Icon(icon, color: _avatar == id ? AppTheme.primary : AppTheme.darkGrey, size: 24),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        1 => [
            // Por ahora solo Perú.
            const InputDecorator(
              decoration: InputDecoration(labelText: 'País', prefixIcon: Icon(Icons.public)),
              child: Text(peruCountry),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const ValueKey('department'),
              initialValue: _department,
              isExpanded: true,
              menuMaxHeight: 360,
              decoration: const InputDecoration(labelText: 'Departamento', prefixIcon: Icon(Icons.map_outlined)),
              items: [for (final d in peruProvinces.keys) DropdownMenuItem(value: d, child: Text(d))],
              onChanged: (d) => setState(() {
                _department = d;
                // Un departamento con una sola provincia (Callao) la elige solo.
                final list = peruProvinces[d] ?? const <String>[];
                _province = list.length == 1 ? list.first : null;
              }),
              validator: (v) => v == null ? 'Elige tu departamento' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              // Clave por departamento: al cambiarlo, la provincia empieza de cero.
              key: ValueKey('province-$_department'),
              initialValue: _province,
              isExpanded: true,
              menuMaxHeight: 360,
              decoration: const InputDecoration(labelText: 'Provincia', prefixIcon: Icon(Icons.place_outlined)),
              disabledHint: const Text('Primero elige el departamento'),
              items: [
                for (final p in peruProvinces[_department] ?? const <String>[]) DropdownMenuItem(value: p, child: Text(p)),
              ],
              onChanged: _department == null ? null : (p) => setState(() => _province = p),
              validator: (v) => v == null ? 'Elige tu provincia' : null,
            ),
          ],
        2 => [
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Celular (opcional)',
                prefixText: '+51 ',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) =>
                  (v ?? '').isEmpty || RegExp(r'^9\d{8}$').hasMatch(v!) ? null : '9 dígitos, empieza en 9',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _next(),
              decoration: const InputDecoration(labelText: 'Correo electrónico', prefixIcon: Icon(Icons.mail_outline)),
              validator: _validEmail,
            ),
          ],
        3 => [
            // Cuenta nueva: el gestor de contraseñas (Google, iCloud) ofrece
            // generar/guardar la contraseña con este correo.
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.newUsername],
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Correo electrónico', prefixIcon: Icon(Icons.mail_outline)),
              validator: _validEmail,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _next(),
              decoration: InputDecoration(
                labelText: 'Contraseña',
                helperText: 'Mínimo 6 caracteres',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AppTheme.darkGrey),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) => (v ?? '').length < 6 || v!.length > 128 ? 'Entre 6 y 128 caracteres' : null,
            ),
          ],
        4 => [
            TextFormField(
              controller: _weight,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Peso (opcional)', suffixText: 'kg', prefixIcon: Icon(Icons.monitor_weight_outlined)),
              validator: (v) => _validRange(v, 20, 500, 'kg'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _height,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _next(),
              decoration: const InputDecoration(labelText: 'Talla (opcional)', suffixText: 'cm', prefixIcon: Icon(Icons.height)),
              validator: (v) => _validRange(v, 50, 300, 'cm'),
            ),
          ],
        5 => [
            Text('Tu objetivo', style: AppTheme.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (id, label) in _goals)
                  ChoiceChip(
                    label: Text(label),
                    selected: _goal == id,
                    onSelected: (_) => setState(() => _goal = id),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Días por semana', style: AppTheme.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var d = 2; d <= 7; d++)
                  ChoiceChip(
                    key: ValueKey('days-$d'),
                    label: Text('$d'),
                    selected: _days == d,
                    onSelected: (_) => setState(() => _days = d),
                  ),
              ],
            ),
          ],
        6 => [
            for (final f in AppFeature.all)
              FeatureTile(
                feature: f,
                selected: _features.contains(f.id),
                onChanged: (on) => setState(() => on ? _features.add(f.id) : _features.remove(f.id)),
              ),
            const SizedBox(height: 4),
            Text(
              'Esto activa o desactiva funciones en la app. Puedes ajustarlo luego en Menú → Mi cuenta → Funciones de la app.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
          ],
        _ => [
            _ModeTile(
              key: const ValueKey('mode-solo'),
              icon: Icons.person_outline,
              label: 'Por mi cuenta',
              description: 'Entreno a mi ritmo. Puedo unirme a un club después.',
              selected: _withTeam == false,
              onTap: () => setState(() => _withTeam = false),
            ),
            _ModeTile(
              key: const ValueKey('mode-team'),
              icon: Icons.groups_outlined,
              label: 'Con un team running',
              description: 'Ya corro con un club o quiero sumarme a uno.',
              selected: _withTeam == true,
              onTap: () => setState(() => _withTeam = true),
            ),
            if (_withTeam == true) ...[
              const SizedBox(height: 16),
              ClubPicker(
                selected: _club,
                directory: widget.directory,
                onChanged: (c) => setState(() => _club = c),
              ),
            ],
          ],
      };

  Widget _stepView(int step) {
    final current = step == _step;
    final (title, subtitle) = _heading(step);
    Widget child = Form(
      key: _forms[step],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTheme.headlineLarge),
          const SizedBox(height: 6),
          Text(subtitle, style: AppTheme.bodyMedium),
          const SizedBox(height: 24),
          ..._fields(step),
        ],
      ),
    );
    if (current) {
      final curve = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
      child = FadeTransition(
        opacity: curve,
        child: SlideTransition(
          position: Tween(begin: Offset(_forward ? 0.08 : -0.08, 0), end: Offset.zero).animate(curve),
          child: child,
        ),
      );
    }
    // Las demás pantallas quedan montadas (para el autocompletar) pero sin
    // verse ni recibir el foco.
    return Offstage(offstage: !current, child: ExcludeFocus(excluding: !current, child: child));
  }

  @override
  Widget build(BuildContext context) {
    final last = _isLast;
    final canContinue = switch (_step) {
      RegisterScreen.stepRunMode => _withTeam == false || _chosenClub != null,
      RegisterScreen.stepFeatures => _features.isNotEmpty,
      _ => true,
    };
    return PopScope(
      canPop: _step == 0 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          leading: IconButton(
            tooltip: _step == 0 ? 'Volver' : 'Pantalla anterior',
            icon: const Icon(Icons.arrow_back),
            onPressed: _saving ? null : _back,
          ),
          title: Text(widget.coach ? 'CUENTA DE COACH' : 'CREAR CUENTA', style: AppTheme.labelLarge),
        ),
        body: SafeArea(
          child: Center(
            // En escritorio el formulario no se estira de lado a lado.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Paso ${_step + 1} de $_total', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                        const SizedBox(height: 8),
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: (_step + 1) / _total),
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          builder: (_, value, _) => LinearProgressIndicator(value: value, minHeight: 3),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [for (var i = 0; i < RegisterScreen.stepCount; i++) _stepView(i)],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(_error!, style: TextStyle(color: AppTheme.error, fontSize: 13)),
                          ),
                        NeonButton(
                          label: last ? 'Crear cuenta' : 'Continuar',
                          icon: last ? Icons.person_add : Icons.arrow_forward,
                          onPressed: canContinue ? _next : null,
                          isLoading: _saving,
                        ),
                        if (_step == 0)
                          TextButton(
                            onPressed: _back,
                            child: Text('Ya tengo cuenta - INICIAR SESIÓN', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opción de «¿Cómo corres?» (una sola a la vez).
class _ModeTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTile({super.key, required this.icon, required this.label, required this.description, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppTheme.primary.withValues(alpha: 0.10) : AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppTheme.corners,
            side: BorderSide(color: selected ? AppTheme.primary : AppTheme.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Icon(icon, size: 24, color: selected ? AppTheme.primary : AppTheme.grey),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: AppTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(description, style: AppTheme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    size: 22,
                    color: selected ? AppTheme.primary : AppTheme.darkGrey,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
