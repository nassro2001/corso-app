import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notifications/trip_alerts.dart';

/// Onglet Compte : profil (modifiable), adresses enregistrées, déconnexion,
/// suppression du compte (exigée par l'App Store).
class AccountTab extends StatefulWidget {
  const AccountTab({
    super.key,
    required this.profiles,
    required this.savedPlaces,
    required this.bottomInset,
    required this.onLogout,
    required this.onDeleteAccount,
    this.contact,
    this.alerts,
  });

  /// Réglage des alertes de course ; `null` : section masquée.
  final TripAlerts? alerts;

  final ProfileService profiles;
  final List<Place> savedPlaces;
  final double bottomInset;
  final VoidCallback onLogout;
  final VoidCallback onDeleteAccount;

  /// Numéro (ou e-mail) vérifié à la connexion, s'il est connu.
  final String? contact;

  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  Future<void> _edit() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (context) => _EditProfileSheet(profiles: widget.profiles),
    );
    if (changed == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Profil enregistré')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profiles.current;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: CorsoColors.background,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, widget.bottomInset),
          children: [
            Text(
              'Compte',
              style: CorsoFonts.saira(size: 28, color: CorsoColors.navy),
            ),
            const SizedBox(height: 16),
            _ProfileCard(
              profile: p,
              contact: widget.contact,
              onEdit: p == null ? null : _edit,
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Adresses enregistrées'),
            _Group(
              children: [
                if (widget.savedPlaces.isEmpty)
                  const _Row(
                    icon: Icons.star_outline_rounded,
                    title: 'Aucune adresse enregistrée',
                  )
                else
                  for (final place in widget.savedPlaces)
                    _Row(
                      icon: Icons.star_outline_rounded,
                      title: place.label ?? place.name,
                      subtitle: '${place.name} · ${place.area}',
                    ),
              ],
            ),
            if (widget.alerts case final alerts?) ...[
              const SizedBox(height: 24),
              const _SectionTitle('Notifications'),
              ListenableBuilder(
                listenable: alerts,
                builder: (context, _) => _Group(
                  children: [
                    _SwitchRow(
                      key: const Key('trip-alerts'),
                      icon: Icons.notifications_none_rounded,
                      title: 'Étapes de la course',
                      subtitle: 'Transporteur en route, arrivé, livraison',
                      value: alerts.enabled,
                      onChanged: alerts.setEnabled,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Si rien n\'arrive, autorisez aussi CORSO dans les réglages '
                  'de notifications du téléphone.',
                  style: CorsoFonts.manrope(
                    size: 15,
                    color: CorsoColors.asphalt,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            _Group(
              children: [
                _Row(
                  key: const Key('logout'),
                  icon: Icons.logout_rounded,
                  title: 'Se déconnecter',
                  color: CorsoColors.error,
                  onTap: widget.onLogout,
                ),
              ],
            ),
            const SizedBox(height: 24),
            _Group(
              children: [
                _Row(
                  key: const Key('delete-account'),
                  icon: Icons.delete_outline_rounded,
                  title: 'Supprimer mon compte',
                  color: CorsoColors.error,
                  onTap: widget.onDeleteAccount,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Efface votre profil, votre numéro et vos adresses. '
                'Possible une fois vos courses terminées.',
                style: CorsoFonts.manrope(size: 15, color: CorsoColors.asphalt),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile, this.contact, this.onEdit});

  final CustomerProfile? profile;
  final String? contact;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final name = p == null
        ? 'Profil à compléter'
        : '${p.firstName} ${p.lastName}';
    final kind = p == null
        ? null
        : p.type == CustomerType.business
        ? (p.companyName ?? 'Entreprise')
        : 'Particulier';
    final initials = p == null
        ? ''
        : '${p.firstName.isEmpty ? '' : p.firstName[0]}'
                  '${p.lastName.isEmpty ? '' : p.lastName[0]}'
              .toUpperCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: CorsoColors.navy,
                  child: p == null
                      ? const Icon(Icons.person_outline, color: Colors.white)
                      : Text(
                          initials,
                          style: CorsoFonts.saira(
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: CorsoFonts.manrope(
                        size: 20,
                        weight: FontWeight.w800,
                        color: CorsoColors.navy,
                      ),
                    ),
                    for (final line in [?kind, ?contact])
                      Text(
                        line,
                        style: CorsoFonts.manrope(
                          size: 15,
                          color: CorsoColors.asphalt,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (onEdit != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              key: const Key('profile-edit'),
              onPressed: onEdit,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: CorsoColors.navy,
                side: const BorderSide(color: CorsoColors.border, width: 2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: CorsoFonts.manrope(
                  size: 17,
                  weight: FontWeight.w700,
                ),
              ),
              child: const Text('Modifier le profil'),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: CorsoFonts.manrope(
          size: 17,
          weight: FontWeight.w800,
          color: CorsoColors.navy,
        ),
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 56,
                color: Color(0xFFF0EEEA),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = CorsoColors.navy,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(
              icon,
              color: color == CorsoColors.navy ? CorsoColors.orangeDark : color,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: CorsoFonts.manrope(
                      size: 17,
                      weight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: CorsoFonts.manrope(
                        size: 15,
                        color: CorsoColors.asphalt,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      child: Semantics(button: true, child: row),
    );
  }
}

/// Ligne avec interrupteur (switch iOS sur iPhone) ; toute la ligne bascule.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Icon(icon, color: CorsoColors.orangeDark),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: CorsoFonts.manrope(
                          size: 17,
                          weight: FontWeight.w700,
                          color: CorsoColors.navy,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: CorsoFonts.manrope(
                            size: 15,
                            color: CorsoColors.asphalt,
                          ),
                        ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: value,
                  activeTrackColor: CorsoColors.orange,
                  onChanged: onChanged,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Modification du profil : prénom, nom, particulier ou entreprise.
class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.profiles});

  final ProfileService profiles;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final CustomerProfile _initial = widget.profiles.current!;
  late final _first = TextEditingController(text: _initial.firstName);
  late final _last = TextEditingController(text: _initial.lastName);
  late final _company = TextEditingController(text: _initial.companyName);
  late CustomerType _type = _initial.type;
  bool _saving = false;
  String? _error;

  bool get _valid =>
      _first.text.trim().length >= 2 &&
      _last.text.trim().length >= 2 &&
      (_type == CustomerType.individual || _company.text.trim().length >= 2);

  @override
  void initState() {
    super.initState();
    for (final c in [_first, _last, _company]) {
      c.addListener(() => setState(() => _error = null));
    }
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _company.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.profiles.save(
        CustomerProfile(
          firstName: _first.text.trim(),
          lastName: _last.text.trim(),
          type: _type,
          companyName: _type == CustomerType.business
              ? _company.text.trim()
              : null,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is ApiException && e.statusCode == 400
              ? 'Certaines informations ne sont pas acceptées : utilisez '
                    'seulement des lettres, espaces, apostrophes et traits '
                    "d'union."
              : 'Enregistrement impossible pour le moment. Vérifiez votre '
                    'connexion et réessayez.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('profile-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Votre profil',
                    style: CorsoFonts.saira(size: 24, color: CorsoColors.navy),
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _first,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.givenName],
              decoration: const InputDecoration(labelText: 'Prénom'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _last,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.familyName],
              decoration: const InputDecoration(labelText: 'Nom'),
            ),
            const SizedBox(height: 16),
            SegmentedButton<CustomerType>(
              segments: const [
                ButtonSegment(
                  value: CustomerType.individual,
                  label: Text('Moi-même'),
                ),
                ButtonSegment(
                  value: CustomerType.business,
                  label: Text('Mon entreprise'),
                ),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _type = s.first),
              style: SegmentedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                selectedBackgroundColor: CorsoColors.orangeSoft,
                selectedForegroundColor: CorsoColors.orangeDark,
                foregroundColor: CorsoColors.navy,
                textStyle: CorsoFonts.manrope(
                  size: 15,
                  weight: FontWeight.w700,
                ),
              ),
            ),
            if (_type == CustomerType.business) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _company,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.organizationName],
                decoration: const InputDecoration(
                  labelText: 'Nom de l\'entreprise',
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: CorsoFonts.manrope(size: 15, color: CorsoColors.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('profile-save'),
              onPressed: _valid && !_saving ? _save : null,
              child: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }
}
