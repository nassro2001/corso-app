import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(CorsoClientApp(api: CorsoApiClient()));
}

class CorsoClientApp extends StatelessWidget {
  const CorsoClientApp({super.key, required this.api});

  final CorsoApiClient api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CORSO',
      theme: corsoTheme(),
      home: VehicleChoiceScreen(api: api),
    );
  }
}

/// Écran provisoire : sera remplacé par le parcours A du cadrage
/// (adresses, marchandise, choix du véhicule avec prix, paiement).
class VehicleChoiceScreen extends StatelessWidget {
  const VehicleChoiceScreen({super.key, required this.api});

  final CorsoApiClient api;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Commander une course')),
      body: Column(
        children: [
          FutureBuilder<bool>(
            future: api.isHealthy(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const LinearProgressIndicator();
              return snapshot.data!
                  ? const SizedBox.shrink()
                  : const MaterialBanner(
                      content: Text('Serveur CORSO injoignable'),
                      actions: [SizedBox.shrink()],
                    );
            },
          ),
          Expanded(
            child: ListView(
              children: [
                for (final category in VehicleCategory.values)
                  ListTile(
                    leading: const Icon(Icons.local_shipping_outlined),
                    title: Text(category.label),
                    subtitle: Text(category.capacity),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
