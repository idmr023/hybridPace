import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../screens/chat/chat_screen.dart';
import 'coach_avatar.dart';
import 'coach_companion_card.dart';

/// Botón pequeño del coach, a la derecha en todas las pestañas (va encima del
/// botón flotante de cada pantalla, p. ej. «Subir» o «Nuevo reto").
class CoachFab extends StatefulWidget {
  final VoidCallback onTap;
  const CoachFab({super.key, required this.onTap});

  @override
  State<CoachFab> createState() => _CoachFabState();
}

class _CoachFabState extends State<CoachFab> {
  CoachAvatarStyle _style = const CoachAvatarStyle();

  @override
  void initState() {
    super.initState();
    CoachAvatarStyle.load().then((s) {
      if (mounted) setState(() => _style = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Coach',
      child: Semantics(
        button: true,
        label: 'Abrir el coach',
        child: Material(
          key: const ValueKey('coach-fab'),
          color: AppTheme.surface,
          shape: CircleBorder(side: BorderSide(color: AppTheme.primary, width: 1.5)),
          elevation: 4,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onTap,
            child: SizedBox(
              width: 52,
              height: 52,
              child: Center(child: CoachAvatar(size: 40, style: _style, animate: false)),
            ),
          ),
        ),
      ),
    );
  }
}

/// La pestañita del coach: arriba la pregunta del día («¿cómo te fue?»,
/// «¿corriste hoy?») y debajo el chat. [wrap] envuelve el contenido (el
/// shell le pone su MainShellScope para que los botones del coach naveguen).
Future<void> showCoachSheet(BuildContext context, {Widget Function(BuildContext ctx, Widget child)? wrap}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (ctx) {
      final content = Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.9,
          // La barrita para arrastrar la pone el tema de la app.
          child: const ChatScreen(top: CoachCompanionCard()),
        ),
      );
      return wrap == null ? content : wrap(ctx, content);
    },
  );
}
