import 'dart:math' as math;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fade_slide_in.dart';
import '../widgets/fill_scroll_view.dart';

enum _Step { name, type, company, done }

/// Écran 4 : création du profil à la première connexion, en petites étapes
/// (nom, particulier ou entreprise, nom de l'entreprise), puis bienvenue.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, required this.profiles});

  final ProfileService profiles;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _company = TextEditingController();

  _Step _step = _Step.name;
  bool _forward = true;
  CustomerType? _type;
  bool _saving = false;
  String? _error;

  List<_Step> get _inputSteps => [
    _Step.name,
    _Step.type,
    if (_type == CustomerType.business) _Step.company,
  ];

  bool get _nameValid =>
      _firstName.text.trim().length >= 2 && _lastName.text.trim().length >= 2;

  bool get _companyValid => _company.text.trim().length >= 2;

  @override
  void initState() {
    super.initState();
    for (final c in [_firstName, _lastName, _company]) {
      c.addListener(() => setState(() => _error = null));
    }
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _company.dispose();
    super.dispose();
  }

  void _goTo(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = step.index > _step.index;
      _step = step;
      _error = null;
    });
  }

  void _back() {
    final steps = _inputSteps;
    final i = steps.indexOf(_step);
    if (i > 0) _goTo(steps[i - 1]);
  }

  void _next() {
    switch (_step) {
      case _Step.name:
        _goTo(_Step.type);
      case _Step.type:
        _type == CustomerType.business ? _goTo(_Step.company) : _finish();
      case _Step.company:
        _finish();
      case _Step.done:
        break;
    }
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      await widget.profiles.save(
        CustomerProfile(
          firstName: _firstName.text.trim(),
          lastName: _lastName.text.trim(),
          type: _type!,
          companyName: _type == CustomerType.business
              ? _company.text.trim()
              : null,
        ),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      _goTo(_Step.done);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException && e.statusCode == 400
              ? 'Certaines informations ne sont pas acceptées : '
                    'utilisez seulement des lettres, espaces, apostrophes '
                    "et traits d'union."
              : 'Enregistrement impossible pour le moment. '
                    'Vérifiez votre connexion et réessayez.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = _inputSteps;
    final index = steps.indexOf(_step);
    return PopScope(
      canPop: index <= 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                if (_step != _Step.done)
                  _TopBar(
                    current: index,
                    total: steps.length,
                    onBack: index > 0 && !_saving ? _back : null,
                  ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 380),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey(_step);
                      final dx =
                          (_forward ? 0.18 : -0.18) * (incoming ? 1 : -1);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(
                            begin: Offset(dx, 0),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _buildStep(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case _Step.name:
        return _StepLayout(
          icon: Icons.badge_outlined,
          title: 'Comment vous appelez-vous ?',
          subtitle: 'Le transporteur verra votre prénom pour vous reconnaître.',
          fields: [
            _LabeledField(
              key: const Key('first-name'),
              label: 'Prénom',
              controller: _firstName,
              hint: 'Awa',
              autofill: AutofillHints.givenName,
              autofocus: true,
              action: TextInputAction.next,
            ),
            _LabeledField(
              key: const Key('last-name'),
              label: 'Nom',
              controller: _lastName,
              hint: 'Koné',
              autofill: AutofillHints.familyName,
              action: TextInputAction.done,
              onSubmitted: _nameValid ? _next : null,
            ),
          ],
          error: _error,
          button: _PrimaryButton(
            label: 'Continuer',
            onPressed: _nameValid ? _next : null,
            busy: false,
          ),
        );
      case _Step.type:
        return _StepLayout(
          icon: Icons.local_shipping_outlined,
          title: 'Vous commandez pour…',
          subtitle:
              'Vous pourrez changer ce choix plus tard dans les réglages.',
          fields: [
            _ChoiceCard(
              key: const Key('type-individual'),
              icon: Icons.person_outline_rounded,
              title: 'Moi-même',
              description: 'Déménagement, achats, envois personnels.',
              selected: _type == CustomerType.individual,
              onTap: () => _choose(CustomerType.individual),
            ),
            _ChoiceCard(
              key: const Key('type-business'),
              icon: Icons.storefront_outlined,
              title: 'Mon entreprise',
              description:
                  'Livraisons régulières, factures au nom de la société.',
              selected: _type == CustomerType.business,
              onTap: () => _choose(CustomerType.business),
            ),
          ],
          error: _error,
          button: _PrimaryButton(
            label: _type == CustomerType.business ? 'Continuer' : 'Terminer',
            onPressed: _type != null && !_saving ? _next : null,
            busy: _saving,
          ),
        );
      case _Step.company:
        return _StepLayout(
          icon: Icons.storefront_outlined,
          title: 'Quel est le nom de votre entreprise ?',
          subtitle: 'Il apparaîtra sur vos factures.',
          fields: [
            _LabeledField(
              key: const Key('company'),
              label: 'Nom de l\'entreprise',
              controller: _company,
              hint: 'Ets Koné & Fils',
              autofill: AutofillHints.organizationName,
              autofocus: true,
              action: TextInputAction.done,
              allowDigits: true,
              onSubmitted: _companyValid && !_saving ? _finish : null,
            ),
          ],
          error: _error,
          button: _PrimaryButton(
            label: 'Terminer',
            onPressed: _companyValid && !_saving ? _finish : null,
            busy: _saving,
          ),
        );
      case _Step.done:
        return _Done(
          firstName: _firstName.text.trim(),
          fullName: '${_firstName.text.trim()} ${_lastName.text.trim()}',
          account: _type == CustomerType.business
              ? 'Entreprise · ${_company.text.trim()}'
              : 'Particulier',
        );
    }
  }

  void _choose(CustomerType type) {
    HapticFeedback.selectionClick();
    setState(() => _type = type);
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.current,
    required this.total,
    required this.onBack,
  });

  final int current;
  final int total;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
      child: Row(
        children: [
          AnimatedOpacity(
            opacity: onBack == null ? 0 : 1,
            duration: const Duration(milliseconds: 200),
            child: IconButton(
              onPressed: onBack,
              tooltip: 'Étape précédente',
              style: IconButton.styleFrom(
                minimumSize: const Size.square(48),
                foregroundColor: CorsoColors.navy,
              ),
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              label: 'Étape ${current + 1} sur $total',
              child: Row(
                children: [
                  for (var i = 0; i < total; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: _Segment(filled: i <= current)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          ExcludeSemantics(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                '${current + 1}/$total',
                key: ValueKey('$current/$total'),
                style: CorsoFonts.manrope(
                  size: 13,
                  weight: FontWeight.w700,
                  color: CorsoColors.asphalt,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Segment de la barre de progression : se remplit de gauche à droite.
class _Segment extends StatelessWidget {
  const _Segment({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: CorsoColors.border),
            TweenAnimationBuilder<double>(
              tween: Tween(end: filled ? 1 : 0),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value,
                child: const ColoredBox(color: CorsoColors.orange),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mise en page commune : icône, titre, texte, champs, bouton en bas.
/// Chaque élément entre en cascade.
class _StepLayout extends StatelessWidget {
  const _StepLayout({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.fields,
    required this.button,
    this.error,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> fields;
  final Widget button;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    var i = 0;
    Widget item(Widget child) =>
        FadeSlideIn(delay: FadeSlideIn.step(i++), child: child);

    return FillScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        item(
          Align(
            alignment: Alignment.centerLeft,
            child: _PopIcon(icon: icon),
          ),
        ),
        const SizedBox(height: 20),
        item(Text(title, style: text.headlineMedium)),
        const SizedBox(height: 8),
        item(Text(subtitle, style: text.bodyLarge)),
        const SizedBox(height: 24),
        for (final field in fields) ...[
          item(field),
          const SizedBox(height: 16),
        ],
        if (error != null)
          Text(
            error!,
            style: text.bodySmall?.copyWith(color: CorsoColors.error),
          ),
        const Spacer(),
        const SizedBox(height: 16),
        item(button),
      ],
    );
  }
}

/// Pastille d'icône qui apparaît avec un petit rebond.
class _PopIcon extends StatelessWidget {
  const _PopIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: CorsoColors.orangeSoft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(icon, size: 28, color: CorsoColors.orangeDark),
      ),
    );
  }
}

class _LabeledField extends StatefulWidget {
  const _LabeledField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    required this.autofill,
    required this.action,
    this.autofocus = false,
    this.allowDigits = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final String autofill;
  final TextInputAction action;
  final bool autofocus;
  final bool allowDigits;
  final VoidCallback? onSubmitted;

  @override
  State<_LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<_LabeledField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = CorsoFonts.manrope(
      size: 17,
      weight: FontWeight.w600,
      color: CorsoColors.navy,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.label,
          style: CorsoFonts.manrope(
            size: 14,
            weight: FontWeight.w600,
            color: CorsoColors.navy,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _focus.hasFocus ? CorsoColors.orange : CorsoColors.border,
              width: 2,
            ),
          ),
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            autofocus: widget.autofocus,
            autofillHints: [widget.autofill],
            textCapitalization: TextCapitalization.words,
            textInputAction: widget.action,
            autocorrect: false,
            inputFormatters: [
              if (!widget.allowDigits)
                FilteringTextInputFormatter.deny(RegExp(r'\d')),
              // Limites du serveur : 50 pour un nom, 100 pour une entreprise.
              LengthLimitingTextInputFormatter(widget.allowDigits ? 100 : 50),
            ],
            onSubmitted: (_) => widget.onSubmitted?.call(),
            style: style,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: style.copyWith(color: CorsoColors.placeholder),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ),
      ],
    );
  }
}

/// Grande carte à choisir ; la sélection s'anime (bordure, fond, coche).
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedScale(
        scale: selected ? 1.0 : 0.98,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: selected ? CorsoColors.orangeSoft : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? CorsoColors.orange : CorsoColors.border,
                  width: 2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: CorsoColors.orange.withValues(alpha: 0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : const [],
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: selected
                          ? CorsoColors.orange
                          : CorsoColors.orangeSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      icon,
                      color: selected
                          ? CorsoColors.navy
                          : CorsoColors.orangeDark,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: CorsoFonts.manrope(
                            size: 16,
                            weight: FontWeight.w700,
                            color: CorsoColors.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          description,
                          style: CorsoFonts.manrope(
                            size: 13,
                            color: CorsoColors.asphalt,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: const Duration(milliseconds: 380),
                    curve: selected ? Curves.elasticOut : Curves.easeIn,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        color: CorsoColors.orange,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: CorsoColors.navy,
                      ),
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

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    required this.busy,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: busy
            ? const SizedBox.square(
                key: ValueKey('busy'),
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: CorsoColors.onDisabled,
                ),
              )
            : Text(label, key: ValueKey(label)),
      ),
    );
  }
}

/// Dernière étape : le moment fort du parcours, une coche qui se dessine.
class _Done extends StatelessWidget {
  const _Done({
    required this.firstName,
    required this.fullName,
    required this.account,
  });

  final String firstName;
  final String fullName;
  final String account;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FillScrollView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      children: [
        const Center(child: _SuccessBadge()),
        const SizedBox(height: 32),
        FadeSlideIn(
          delay: const Duration(milliseconds: 550),
          child: Text(
            'Bienvenue, $firstName !',
            textAlign: TextAlign.center,
            style: text.headlineMedium,
          ),
        ),
        const SizedBox(height: 8),
        FadeSlideIn(
          delay: const Duration(milliseconds: 650),
          child: Text(
            'Votre compte CORSO est prêt. Commandez votre premier camion '
            'en quelques minutes.',
            textAlign: TextAlign.center,
            style: text.bodyLarge,
          ),
        ),
        const SizedBox(height: 28),
        FadeSlideIn(
          delay: const Duration(milliseconds: 750),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CorsoColors.background,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                _SummaryRow(label: 'Nom', value: fullName),
                const Divider(height: 24, color: CorsoColors.border),
                _SummaryRow(label: 'Compte', value: account),
              ],
            ),
          ),
        ),
        const Spacer(),
        const SizedBox(height: 24),
        FadeSlideIn(
          delay: const Duration(milliseconds: 850),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: CorsoColors.orange.withValues(alpha: 0.3),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: FilledButton(
              onPressed: () => context.go('/accueil'),
              child: const Text('Commander un camion'),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: CorsoFonts.manrope(size: 14, color: CorsoColors.asphalt),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: CorsoFonts.manrope(
              size: 14,
              weight: FontWeight.w700,
              color: CorsoColors.navy,
            ),
          ),
        ),
      ],
    );
  }
}

/// Cercle orange qui se trace, coche qui se dessine, puis deux ondes.
class _SuccessBadge extends StatefulWidget {
  const _SuccessBadge();

  @override
  State<_SuccessBadge> createState() => _SuccessBadgeState();
}

class _SuccessBadgeState extends State<_SuccessBadge>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Compte créé',
      child: SizedBox.square(
        dimension: 160,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) =>
              CustomPaint(painter: _SuccessPainter(_controller.value)),
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.t);

  final double t;

  double _phase(double start, double end, [Curve curve = Curves.easeOut]) =>
      curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const r = 44.0;

    // Ondes qui s'élargissent et s'effacent.
    for (final start in const [0.45, 0.6]) {
      final p = _phase(start, start + 0.4);
      if (p > 0 && p < 1) {
        canvas.drawCircle(
          c,
          r + 32 * p,
          Paint()
            ..color = CorsoColors.orange.withValues(alpha: 0.35 * (1 - p))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      }
    }

    // Disque qui grossit avec un léger rebond.
    final fill = _phase(0.2, 0.5, Curves.easeOutBack);
    if (fill > 0) {
      canvas.drawCircle(c, r * fill, Paint()..color = CorsoColors.orange);
    }

    // Cercle tracé autour.
    final ring = _phase(0, 0.35);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r + 10),
      -math.pi / 2,
      2 * math.pi * ring,
      false,
      Paint()
        ..color = CorsoColors.orangeLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );

    // Coche dessinée trait par trait.
    final check = _phase(0.45, 0.75);
    if (check > 0) {
      final path = Path()
        ..moveTo(c.dx - 18, c.dy + 1)
        ..lineTo(c.dx - 5, c.dy + 14)
        ..lineTo(c.dx + 20, c.dy - 12);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * check),
        Paint()
          ..color = CorsoColors.navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t;
}
