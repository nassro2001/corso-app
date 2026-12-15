import 'package:corso_core/corso_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Les composants système au style du téléphone : alerte et sélecteur de
/// date iOS sur iPhone, Material sur Android (Apple, Alerts et Pickers ;
/// skill apple-design, cross-platform).
bool isIos(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.iOS;

/// Demande de confirmation : `true` si la personne confirme.
/// [destructive] colore l'action de confirmation en rouge ; « Annuler »
/// (ou [cancelLabel]) reste toujours disponible et n'est jamais en avant.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Annuler',
  bool destructive = false,
}) async {
  Widget action(String label, bool value, {bool isDestructive = false}) {
    void pop(BuildContext context) => Navigator.of(context).pop(value);
    return Builder(
      builder: (context) => isIos(context)
          ? CupertinoDialogAction(
              isDestructiveAction: isDestructive,
              onPressed: () => pop(context),
              child: Text(label),
            )
          : TextButton(
              onPressed: () => pop(context),
              // Largeur à la taille du texte (le thème met les boutons en
              // pleine largeur) : les deux choix restent côte à côte.
              style: TextButton.styleFrom(
                minimumSize: const Size(64, 48),
                foregroundColor: isDestructive ? CorsoColors.error : null,
              ),
              child: Text(label),
            ),
    );
  }

  final ok = await showAdaptiveDialog<bool>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(message),
      actions: [
        action(cancelLabel, false),
        action(confirmLabel, true, isDestructive: destructive),
      ],
    ),
  );
  return ok == true;
}

/// Information à lire, un seul bouton « OK » (Apple, Alerts : purement
/// informative, donc OK suffit).
Future<void> inform(
  BuildContext context, {
  required String title,
  required String message,
}) => showAdaptiveDialog<void>(
  context: context,
  builder: (context) => AlertDialog.adaptive(
    title: Text(title),
    content: Text(message),
    actions: [
      isIos(context)
          ? CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            )
          : TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
              child: const Text('OK'),
            ),
    ],
  ),
);

/// Choix d'un jour et d'une heure entre [first] et [last] : roue iOS sur
/// iPhone, calendrier puis horloge Material sur Android.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  String title = 'Jour et heure du chargement',
}) async {
  if (!isIos(context)) {
    // Boutons du thème en pleine largeur : dans ces fenêtres, ils
    // s'empileraient. On les remet côte à côte (Annuler, puis Suivant).
    Widget sideBySide(BuildContext context, Widget? child) {
      final theme = Theme.of(context);
      return Theme(
        data: theme.copyWith(
          textButtonTheme: TextButtonThemeData(
            style: theme.textButtonTheme.style?.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
            ),
          ),
        ),
        child: child!,
      );
    }

    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: 'Jour du chargement',
      cancelText: 'Annuler',
      confirmText: 'Suivant',
      builder: sideBySide,
    );
    if (day == null || !context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Heure du chargement',
      cancelText: 'Annuler',
      confirmText: 'Valider',
      builder: sideBySide,
    );
    if (time == null) return null;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  // La roue avance de 5 en 5 minutes : l'heure de départ doit tomber juste.
  final start = DateTime(
    initial.year,
    initial.month,
    initial.day,
    initial.hour,
    initial.minute - initial.minute % 5,
  );
  var chosen = start;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    builder: (context) => Container(
      height: 320,
      padding: const EdgeInsets.only(top: 6),
      color: CupertinoColors.systemBackground.resolveFrom(context),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Row(
              children: [
                CupertinoButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
                Expanded(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                CupertinoButton(
                  onPressed: () => Navigator.of(context).pop(chosen),
                  child: const Text(
                    'OK',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            Expanded(
              child: CupertinoDatePicker(
                initialDateTime: start.isBefore(first) ? first : start,
                minimumDate: first,
                maximumDate: last,
                use24hFormat: true,
                minuteInterval: 5,
                onDateTimeChanged: (value) => chosen = value,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
