import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';

/// Provisoire : l'écran Profil sera codé une fois sa maquette validée.
class ProfilePendingScreen extends StatelessWidget {
  const ProfilePendingScreen({super.key});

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
              Text('Vous êtes connecté', style: text.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'L\'écran suivant, votre profil, arrive à la prochaine étape.',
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
