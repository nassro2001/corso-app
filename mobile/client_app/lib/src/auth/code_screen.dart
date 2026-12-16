import 'dart:async';

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../widgets/fill_scroll_view.dart';

/// Destination du code, transmise par l'écran de connexion.
class CodeRequest {
  const CodeRequest({required this.channel, required this.destination});

  final LoginChannel channel;
  final String destination;

  bool get isSms => channel == LoginChannel.sms;

  String get displayDestination =>
      isSms ? IvorianPhone.international(destination) : destination;
}

/// Écran 3 : saisie du code à 6 chiffres.
class CodeScreen extends StatefulWidget {
  const CodeScreen({
    super.key,
    required this.auth,
    required this.request,
    this.resendDelay = const Duration(seconds: 30),
  });

  final AuthService auth;
  final CodeRequest request;
  final Duration resendDelay;

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

enum _Status { typing, checking, wrong, verified }

class _CodeScreenState extends State<CodeScreen> {
  static const _length = 6;

  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  Timer? _next;
  late int _secondsLeft;
  _Status _status = _Status.typing;
  bool _resent = false;

  /// Message d'erreur sous les cases (code faux, réseau, trop de demandes).
  String? _error;
  // Profil pas encore renseigné : direction l'écran Profil.
  bool _needsProfile = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _next?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Après le bon code : Profil à remplir, ou « Bienvenue, Mehdi ! ».
  void _goNext() {
    _next?.cancel();
    if (mounted) context.go(_needsProfile ? '/profil' : '/bon-retour');
  }

  void _startCountdown() {
    _timer?.cancel();
    _secondsLeft = widget.resendDelay.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft <= 1) timer.cancel();
      setState(() => _secondsLeft--);
    });
  }

  void _onChanged(String value) {
    setState(() {
      _status = _Status.typing;
      _resent = false;
    });
    if (value.length == _length) _verify();
  }

  Future<void> _verify() async {
    if (_code.text.length != _length || _status == _Status.checking) return;
    setState(() => _status = _Status.checking);
    final sms = widget.request.isSms ? 'SMS' : 'message';
    try {
      final result = await widget.auth.verifyCode(
        channel: widget.request.channel,
        destination: widget.request.destination,
        code: _code.text,
      );
      if (!mounted) return;
      setState(() {
        _status = _Status.verified;
        _needsProfile = !result.profileComplete;
        _error = null;
      });
      _timer?.cancel();
      _focus.unfocus();
      HapticFeedback.mediumImpact();
      // Connexion automatique : le temps de voir la coche, puis la suite.
      _next = Timer(const Duration(milliseconds: 700), _goNext);
    } on InvalidCodeException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _Status.wrong;
        _error = switch (e.attemptsLeft) {
          0 => 'Code expiré ou trop d\'essais. Demandez un nouveau code.',
          1 =>
            'Code incorrect. Dernier essai avant de devoir redemander un code.',
          final n =>
            'Code incorrect. Vérifiez le $sms. Il vous reste $n essais.',
        };
        // Plus d'essai : on autorise tout de suite un nouvel envoi.
        if (e.attemptsLeft == 0) {
          _timer?.cancel();
          _secondsLeft = 0;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _Status.wrong;
        _error = e.message;
      });
    }
  }

  Future<void> _resend() async {
    _code.clear();
    setState(() {
      _status = _Status.typing;
      _resent = true;
      _error = null;
    });
    _startCountdown();
    try {
      await widget.auth.requestCode(
        channel: widget.request.channel,
        destination: widget.request.destination,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _resent = false;
        _status = _Status.wrong;
        _error = e.message;
        if (e.retryAfter != null) {
          _timer?.cancel();
          _secondsLeft = e.retryAfter!.clamp(1, 3600);
          _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
            if (_secondsLeft <= 1) timer.cancel();
            setState(() => _secondsLeft--);
          });
        }
      });
    }
  }

  void _showHelp() {
    final sms = widget.request.isSms;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: CorsoColors.surface,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                sms ? 'Pas de SMS reçu ?' : 'Pas d\'e-mail reçu ?',
                style: CorsoFonts.saira(size: 22, color: CorsoColors.navy),
              ),
              const SizedBox(height: 16),
              for (final tip in [
                sms
                    ? 'Vérifiez le numéro : ${widget.request.displayDestination}.'
                    : 'Vérifiez l\'adresse : ${widget.request.displayDestination}.',
                sms
                    ? 'Le SMS peut mettre jusqu\'à une minute à arriver.'
                    : 'Regardez dans les courriers indésirables.',
                'Après 30 secondes, vous pouvez demander un nouveau code.',
              ]) ...[
                Text('•  $tip', style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Compris'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final request = widget.request;
    final verified = _status == _Status.verified;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: CorsoColors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: FillScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => context.pop(),
                  tooltip: 'Retour',
                  iconSize: 24,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(48),
                    foregroundColor: CorsoColors.navy,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: CorsoColors.orangeSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          request.isSms
                              ? Icons.sms_outlined
                              : Icons.mark_email_unread_outlined,
                          size: 32,
                          color: CorsoColors.orangeDark,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      request.isSms
                          ? 'Entrez le code reçu par SMS'
                          : 'Entrez le code reçu par e-mail',
                      style: text.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          request.isSms ? 'Envoyé au ' : 'Envoyé à ',
                          style: text.bodyLarge,
                        ),
                        Text(
                          '${request.displayDestination}.',
                          style: text.bodyLarge?.copyWith(
                            color: CorsoColors.navy,
                            fontWeight: FontWeight.w700,
                            fontVariations: const [FontVariation.weight(700)],
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.pop(),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            foregroundColor: CorsoColors.orangeDark,
                          ),
                          child: const Text('Modifier'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Code à 6 chiffres',
                      style: CorsoFonts.manrope(
                        size: 14,
                        weight: FontWeight.w600,
                        color: CorsoColors.navy,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _OtpField(
                      controller: _code,
                      focusNode: _focus,
                      length: _length,
                      status: _status,
                      onChanged: _onChanged,
                    ),
                    const SizedBox(height: 12),
                    if (_status == _Status.wrong)
                      Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: CorsoColors.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error ??
                                  'Code incorrect. Vérifiez le '
                                      '${request.isSms ? 'SMS' : 'message'} '
                                      'et réessayez.',
                              style: CorsoFonts.manrope(
                                size: 14,
                                weight: FontWeight.w600,
                                color: CorsoColors.error,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        'Le code est valable 10 minutes.',
                        style: text.bodySmall,
                      ),
                    const SizedBox(height: 20),
                    if (!verified)
                      SizedBox(
                        height: 48,
                        child: Center(
                          child: _secondsLeft > 0
                              ? Text.rich(
                                  TextSpan(
                                    text: 'Renvoyer le code dans ',
                                    children: [
                                      TextSpan(
                                        text: _countdown,
                                        style: TextStyle(
                                          color: CorsoColors.navy,
                                          fontWeight: FontWeight.w700,
                                          fontVariations: [
                                            FontVariation.weight(700),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: CorsoFonts.manrope(
                                    size: 15,
                                    color: CorsoColors.asphalt,
                                  ),
                                )
                              : TextButton(
                                  onPressed: _resend,
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    foregroundColor: CorsoColors.orangeDark,
                                  ),
                                  child: const Text('Renvoyer le code'),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_resent && !verified)
                      _Banner(
                        color: CorsoColors.orangeSoft,
                        foreground: CorsoColors.navy,
                        icon: Icons.sms_outlined,
                        iconColor: CorsoColors.orangeDark,
                        title: request.isSms
                            ? 'Nouveau code envoyé par SMS.'
                            : 'Nouveau code envoyé par e-mail.',
                      ),
                    if (verified)
                      _Banner(
                        color: CorsoColors.successSoft,
                        foreground: CorsoColors.successText,
                        icon: Icons.check_circle_outline_rounded,
                        iconColor: CorsoColors.success,
                        title: request.isSms
                            ? 'Numéro vérifié'
                            : 'Adresse vérifiée',
                        body: _needsProfile
                            ? 'Vous êtes connecté. Créons votre profil…'
                            : 'Vous êtes connecté. Un instant…',
                      ),
                    if (_resent || verified) const SizedBox(height: 14),
                    // Pas de bouton : le code part au 6e chiffre et la suite
                    // s'ouvre seule. Ici, seulement l'état en cours.
                    SizedBox(
                      height: 56,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _status == _Status.checking
                            ? Row(
                                key: const ValueKey('checking'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: CorsoColors.orange,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Vérification du code…',
                                    style: CorsoFonts.manrope(
                                      size: 15,
                                      weight: FontWeight.w600,
                                      color: CorsoColors.navy,
                                    ),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _showHelp,
                      child: Text(
                        request.isSms
                            ? 'Je n\'ai pas reçu de SMS'
                            : 'Je n\'ai pas reçu d\'e-mail',
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _countdown {
    final s = _secondsLeft.clamp(0, 3600);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// Six cases visibles ; un champ invisible par-dessus reçoit la saisie
/// (et le remplissage automatique du code SMS sur Android).
class _OtpField extends StatelessWidget {
  const _OtpField({
    required this.controller,
    required this.focusNode,
    required this.length,
    required this.status,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final _Status status;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final code = controller.text;
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _box(i, code)),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                key: const Key('otp-input'),
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                enabled: status != _Status.verified,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: length,
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: onChanged,
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  labelText: 'Code à 6 chiffres',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(int i, String code) {
    final digit = i < code.length ? code[i] : '';
    final active =
        focusNode.hasFocus &&
        status != _Status.verified &&
        i == (code.length < length ? code.length : length - 1);

    var border = CorsoColors.fieldBorder;
    var fill = CorsoColors.surface;
    if (digit.isNotEmpty) border = CorsoColors.navy;
    if (active) border = CorsoColors.orange;
    if (status == _Status.wrong) {
      border = CorsoColors.error;
      fill = CorsoColors.errorSoft;
    }
    if (status == _Status.verified) {
      border = CorsoColors.success;
      fill = CorsoColors.successSoft;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 2),
      ),
      child: Text(
        digit,
        style: CorsoFonts.saira(size: 26, color: CorsoColors.navy),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.foreground,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.body,
  });

  final Color color;
  final Color foreground;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: CorsoFonts.manrope(
                      size: 15,
                      weight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                  if (body != null)
                    Text(
                      body!,
                      style: CorsoFonts.manrope(size: 14, color: foreground),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
