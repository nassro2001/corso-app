import 'package:corso_core/corso_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fill_scroll_view.dart';
import 'code_screen.dart';

/// Écran 2 : Connexion par numéro (par défaut) ou par e-mail.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth, this.returning = false});

  final AuthService auth;

  /// Arrivé par « J'ai déjà un compte ».
  final bool returning;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _focus = FocusNode();
  LoginChannel _channel = LoginChannel.sms;
  bool _sending = false;
  String? _error;

  bool get _isPhone => _channel == LoginChannel.sms;
  String get _phoneDigits => IvorianPhone.digitsOf(_phone.text);

  bool get _valid => _isPhone
      ? IvorianPhone.isValidMobile(_phoneDigits)
      : isValidEmail(_email.text);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    _phone.addListener(_onChanged);
    _email.addListener(_onChanged);
  }

  void _onChanged() => setState(() {
    _error = null;
    _noAccount = false;
  });

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toggleChannel() {
    setState(() {
      _channel = _isPhone ? LoginChannel.email : LoginChannel.sms;
      _error = null;
      _noAccount = false;
    });
    _focus.requestFocus();
  }

  /// « J'ai déjà un compte » avec un numéro inconnu : proposer l'inscription.
  bool _noAccount = false;

  Future<void> _submit({bool signUp = false}) async {
    if (!_valid || _sending) return;
    final destination = _isPhone ? _phoneDigits : _email.text.trim();
    setState(() {
      _sending = true;
      _noAccount = false;
    });
    try {
      await widget.auth.requestCode(
        channel: _channel,
        destination: destination,
        existingAccount: widget.returning && !signUp,
      );
      if (!mounted) return;
      context.push(
        '/code',
        extra: CodeRequest(channel: _channel, destination: destination),
      );
    } on ApiException catch (e) {
      // Message du serveur (numéro invalide, compte introuvable, trop de
      // demandes, réseau…).
      setState(() {
        _error = e.message;
        _noAccount = e.code == 'COMPTE_INTROUVABLE';
      });
    } catch (_) {
      setState(
        () => _error =
            'Envoi impossible pour le moment. Vérifiez votre connexion '
            'et réessayez.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = CorsoFonts.manrope(
      size: 14,
      weight: FontWeight.w600,
      color: CorsoColors.navy,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: FillScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Row(
                children: [
                  // Retour à Bienvenue, pour changer d'avis
                  // (« Commencer » ou « J'ai déjà un compte »).
                  if (context.canPop()) ...[
                    IconButton(
                      onPressed: () => context.pop(),
                      tooltip: 'Retour',
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                        foregroundColor: CorsoColors.navy,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const CorsoLogo(),
                ],
              ),
              const SizedBox(height: 24),
              const _RoadIllustration(),
              const SizedBox(height: 28),
              Text(
                widget.returning
                    ? 'Content de vous revoir'
                    : 'Commandez un camion en quelques minutes',
                style: text.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                widget.returning
                    ? 'Connectez-vous avec le numéro ou l\'e-mail '
                          'de votre compte CORSO.'
                    : 'Connectez-vous pour envoyer vos marchandises partout '
                          'en Côte d\'Ivoire.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 24),
              Text(
                _isPhone ? 'Votre numéro de téléphone' : 'Votre adresse e-mail',
                style: label,
              ),
              const SizedBox(height: 8),
              _Field(
                focused: _focus.hasFocus,
                child: _isPhone ? _phoneInput() : _emailInput(),
              ),
              const SizedBox(height: 8),
              Text(
                _error ??
                    (_isPhone
                        ? 'Nous vous envoyons un code par SMS. '
                              'Aucun mot de passe à retenir.'
                        : 'Nous vous envoyons un code par e-mail. '
                              'Aucun mot de passe à retenir.'),
                style: text.bodySmall?.copyWith(
                  color: _error == null ? null : CorsoColors.error,
                ),
              ),
              if (_noAccount)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('create-account'),
                    onPressed: _sending ? null : () => _submit(signUp: true),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                    label: Text(
                      _isPhone
                          ? 'Créer mon compte avec ce numéro'
                          : 'Créer mon compte avec cette adresse',
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: CorsoColors.orangeDark,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
              const Spacer(),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _valid && !_sending ? _submit : null,
                child: _sending
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: CorsoColors.navy,
                        ),
                      )
                    : Text(
                        _isPhone
                            ? 'Recevoir le code par SMS'
                            : 'Recevoir le code par e-mail',
                      ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: _sending ? null : _toggleChannel,
                style: TextButton.styleFrom(
                  foregroundColor: CorsoColors.orangeDark,
                ),
                child: Text(
                  _isPhone
                      ? 'Utiliser mon e-mail plutôt'
                      : 'Utiliser mon numéro plutôt',
                ),
              ),
              const SizedBox(height: 6),
              const _Legal(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneInput() {
    return Row(
      children: [
        Container(
          height: double.infinity,
          padding: const EdgeInsets.only(left: 14, right: 12),
          decoration: const BoxDecoration(
            border: Border(
              right: BorderSide(color: CorsoColors.border, width: 1.5),
            ),
          ),
          child: Row(
            children: [
              const _IvoryCoastFlag(),
              const SizedBox(width: 8),
              Text(
                IvorianPhone.countryCode,
                style: CorsoFonts.manrope(
                  size: 16,
                  weight: FontWeight.w600,
                  color: CorsoColors.navy,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _input(
            key: const Key('phone-input'),
            controller: _phone,
            hint: '07 00 00 00 00',
            keyboard: TextInputType.phone,
            autofill: const [AutofillHints.telephoneNumberNational],
            formatters: const [_IvorianPhoneFormatter()],
            style: CorsoFonts.manrope(
              size: 18,
              weight: FontWeight.w600,
              color: CorsoColors.navy,
              letterSpacing: 0.7,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emailInput() {
    return _input(
      key: const Key('email-input'),
      controller: _email,
      hint: 'nom@exemple.ci',
      keyboard: TextInputType.emailAddress,
      autofill: const [AutofillHints.email],
      style: CorsoFonts.manrope(
        size: 17,
        weight: FontWeight.w600,
        color: CorsoColors.navy,
      ),
    );
  }

  Widget _input({
    required Key key,
    required TextEditingController controller,
    required String hint,
    required TextInputType keyboard,
    required List<String> autofill,
    required TextStyle style,
    List<TextInputFormatter> formatters = const [],
  }) {
    return TextField(
      key: key,
      controller: controller,
      focusNode: _focus,
      keyboardType: keyboard,
      autofillHints: autofill,
      autocorrect: false,
      inputFormatters: formatters,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      style: style,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: style.copyWith(color: CorsoColors.placeholder),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.focused, required this.child});

  final bool focused;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 56,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: focused ? CorsoColors.orange : CorsoColors.border,
          width: 2,
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

/// Garde les chiffres et les groupe par deux : « 07 08 12 34 56 ».
class _IvorianPhoneFormatter extends TextInputFormatter {
  const _IvorianPhoneFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = IvorianPhone.format(IvorianPhone.digitsOf(newValue.text));
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _IvoryCoastFlag extends StatelessWidget {
  const _IvoryCoastFlag();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Côte d\'Ivoire',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: const SizedBox(
          width: 22,
          height: 16,
          child: Row(
            children: [
              Expanded(child: ColoredBox(color: Color(0xFFF77F00))),
              Expanded(child: ColoredBox(color: Colors.white)),
              Expanded(child: ColoredBox(color: Color(0xFF009E60))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legal extends StatefulWidget {
  const _Legal();

  @override
  State<_Legal> createState() => _LegalState();
}

class _LegalState extends State<_Legal> {
  // Les pages légales n'existent pas encore : les liens seront branchés ici.
  final _terms = TapGestureRecognizer();
  final _privacy = TapGestureRecognizer();

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = CorsoFonts.manrope(
      size: 12,
      color: CorsoColors.asphalt,
      height: 1.5,
    );
    final link = base.copyWith(
      color: CorsoColors.orangeDark,
      decoration: TextDecoration.underline,
      decorationColor: CorsoColors.orangeDark,
    );
    return Text.rich(
      TextSpan(
        text: 'En continuant, vous acceptez les ',
        children: [
          TextSpan(
            text: 'Conditions d\'utilisation',
            style: link,
            recognizer: _terms,
          ),
          const TextSpan(text: ' et la '),
          TextSpan(
            text: 'Politique de confidentialité',
            style: link,
            recognizer: _privacy,
          ),
          const TextSpan(text: ' de CORSO.'),
        ],
      ),
      style: base,
      textAlign: TextAlign.center,
    );
  }
}

/// Route stylisée : départ bleu nuit, camion, arrivée orange.
class _RoadIllustration extends StatelessWidget {
  const _RoadIllustration();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        height: 168,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: CorsoColors.orangeSoft,
          borderRadius: BorderRadius.circular(24),
        ),
        child: CustomPaint(painter: _RoadPainter()),
      ),
    );
  }
}

class _RoadPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Dessin conçu sur 342 × 168, centré horizontalement si plus large.
    final scale = size.height / 168;
    canvas.translate((size.width - 342 * scale) / 2, 0);
    canvas.scale(scale);

    final road = Path()
      ..moveTo(-60, 140)
      ..lineTo(-10, 140)
      ..cubicTo(70, 140, 90, 60, 170, 70)
      ..cubicTo(250, 80, 280, 30, 360, 40)
      ..lineTo(420, 40);
    canvas.drawPath(
      road,
      Paint()
        ..color = CorsoColors.orangeLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round,
    );
    final dash = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final metric in road.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 20) {
        canvas.drawPath(metric.extractPath(d, d + 10), dash);
      }
    }

    // Départ.
    canvas.drawCircle(
      const Offset(44, 134),
      11,
      Paint()..color = CorsoColors.navy,
    );
    canvas.drawCircle(const Offset(44, 134), 4, Paint()..color = Colors.white);

    // Arrivée.
    final pin = Path()
      ..moveTo(296, 60)
      ..cubicTo(296, 60, 280, 46, 280, 34)
      ..arcToPoint(const Offset(312, 34), radius: const Radius.circular(16))
      ..cubicTo(312, 46, 296, 60, 296, 60)
      ..close();
    canvas.drawPath(pin, Paint()..color = CorsoColors.orange);
    canvas.drawCircle(
      const Offset(296, 34),
      5.5,
      Paint()..color = Colors.white,
    );

    // Camion.
    canvas.save();
    canvas.translate(150, 44);
    final navy = Paint()..color = CorsoColors.navy;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 6, 40, 24),
        const Radius.circular(3),
      ),
      navy,
    );
    final cab = Path()
      ..moveTo(41, 11)
      ..lineTo(52, 11)
      ..quadraticBezierTo(55.6, 11, 56.5, 13.7)
      ..lineTo(60.5, 21.3)
      ..quadraticBezierTo(61.1, 22.5, 61.1, 23.7)
      ..lineTo(61.1, 30)
      ..lineTo(41, 30)
      ..close();
    canvas.drawPath(cab, navy);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(47, 14, 7, 5),
        const Radius.circular(1),
      ),
      Paint()..color = CorsoColors.orangeSoft,
    );
    for (final x in const [10.0, 50.0]) {
      canvas.drawCircle(Offset(x, 32), 5, navy);
      canvas.drawCircle(
        Offset(x, 32),
        5,
        Paint()
          ..color = CorsoColors.orangeSoft
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
