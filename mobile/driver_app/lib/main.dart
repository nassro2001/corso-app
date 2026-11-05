import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const CorsoDriverApp());
}

class CorsoDriverApp extends StatelessWidget {
  const CorsoDriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CORSO Partner',
      theme: corsoTheme(),
      home: const AvailabilityScreen(),
    );
  }
}

/// Écran provisoire : sera remplacé par le parcours B du cadrage
/// (disponibilité, propositions de mission, statuts, preuves).
class AvailabilityScreen extends StatefulWidget {
  const AvailabilityScreen({super.key});

  @override
  State<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends State<AvailabilityScreen> {
  bool _available = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('CORSO Partner')),
      body: Center(
        child: SwitchListTile(
          title: Text(_available ? 'Disponible' : 'Indisponible'),
          subtitle: const Text('Recevoir des propositions de mission'),
          value: _available,
          onChanged: (value) => setState(() => _available = value),
        ),
      ),
    );
  }
}
