import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

/// Provisoire : l'Accueil (commande d'un camion) sera codé une fois sa
/// maquette validée.
class HomePendingScreen extends StatelessWidget {
  const HomePendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CorsoLogo(),
              const Spacer(),
              Text('Accueil', style: text.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'La commande d\'un camion arrive à la prochaine étape.',
                style: text.bodyLarge,
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
