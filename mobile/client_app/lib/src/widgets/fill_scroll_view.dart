import 'package:flutter/material.dart';

/// Colonne qui remplit l'écran (boutons collés en bas, dans la zone du pouce)
/// mais défile sur les petits téléphones ou quand le clavier est ouvert.
class FillScrollView extends StatelessWidget {
  const FillScrollView({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight:
                constraints.maxHeight -
                (padding?.resolve(TextDirection.ltr).vertical ?? 0),
          ),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
