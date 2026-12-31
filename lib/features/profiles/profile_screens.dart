import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/profiles/profile_service.dart';
import '../../ui/focus.dart';
import '../../ui/remote_field.dart';
import '../../ui/widgets.dart';
import '../parental/pin_dialogs.dart';

const _avatars = <(IconData, Color)>[
  (Icons.face, Color(0xFF3D7BFF)),
  (Icons.face_3, Color(0xFFE5484D)),
  (Icons.child_care, Color(0xFF30A46C)),
  (Icons.pets, Color(0xFFF5A524)),
  (Icons.sports_soccer, Color(0xFF8E4EC6)),
  (Icons.rocket_launch, Color(0xFF12A594)),
  (Icons.music_note, Color(0xFFD6409F)),
  (Icons.star, Color(0xFF6E56CF)),
];

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.avatar, this.size = 96});

  final int avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _avatars[avatar % _avatars.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.18)),
      child: Icon(icon, color: Colors.white, size: size * 0.6),
    );
  }
}

/// "Who is watching?", shown at start when there is more than one profile (PRO-02).
class ProfilePickerScreen extends ConsumerWidget {
  const ProfilePickerScreen({super.key, this.onPicked});

  /// Called after a profile is chosen; pops the route when null.
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final profiles = ref.watch(profilesProvider).value ?? const [];
    final activeId = ref.watch(activeProfileIdProvider);

    Future<void> pick(ProfileRow p) async {
      await switchProfile(ref, p.id);
      if (onPicked != null) {
        onPicked!();
      } else if (context.mounted) {
        Navigator.of(context).pop();
      }
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l.whoIsWatching, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 32),
                FocusTraversalGroup(
                  child: Wrap(
                    spacing: 24,
                    runSpacing: 24,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final p in profiles)
                        _ProfileTile(
                          label: p.name,
                          autofocus: p.id == activeId,
                          avatar: ProfileAvatar(avatar: p.avatar),
                          onPressed: () => pick(p),
                          onLongPress: () => editProfile(context, ref, p),
                        ),
                      _ProfileTile(
                        label: l.addProfile,
                        avatar: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            border: Border.all(color: Theme.of(context).colorScheme.outline, width: 2),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: const Icon(Icons.add, size: 48),
                        ),
                        onPressed: () => editProfile(context, ref, null),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.label,
    required this.avatar,
    required this.onPressed,
    this.onLongPress,
    this.autofocus = false,
  });

  final String label;
  final Widget avatar;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 120,
        child: Column(children: [
          FocusCard(
            autofocus: autofocus,
            borderRadius: 20,
            scale: 1.1,
            onPressed: onPressed,
            onLongPress: onLongPress,
            semanticLabel: label,
            child: avatar,
          ),
          const SizedBox(height: 10),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        ]),
      );
}

/// Creates ([profile] null) or edits a profile: name, avatar, deletion.
/// Guarded by the PIN like other settings (PAR-01).
Future<void> editProfile(BuildContext context, WidgetRef ref, ProfileRow? profile) async {
  if (!await requirePin(context, ref) || !context.mounted) return;
  await showDialog<void>(context: context, builder: (_) => _ProfileDialog(profile: profile));
}

class _ProfileDialog extends ConsumerStatefulWidget {
  const _ProfileDialog({required this.profile});

  final ProfileRow? profile;

  @override
  ConsumerState<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends ConsumerState<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late int _avatar = widget.profile?.avatar ?? 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final service = ref.read(profileServiceProvider);
    final p = widget.profile;
    if (p == null) {
      await service.create(name, avatar: _avatar);
    } else {
      await service.update(p.id, name: name, avatar: _avatar);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final p = widget.profile!;
    if (!await confirmDialog(context, message: l.deleteProfileConfirm(p.name), confirmLabel: l.delete)) return;
    final profiles = ref.read(profileServiceProvider);
    await ref.read(reminderServiceProvider).removeAll(profileId: p.id);
    await profiles.delete(p.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final canDelete = widget.profile != null && (ref.watch(profilesProvider).value?.length ?? 0) > 1;
    return AlertDialog(
      title: Text(widget.profile == null ? l.addProfile : l.editProfile),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RemoteField(
              autofocus: true,
              builder: (node, autofocus) => TextField(
                focusNode: node,
                controller: _name,
                autofocus: autofocus,
                decoration: InputDecoration(labelText: l.profileName),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
            ),
            ),
            const SizedBox(height: 20),
            FocusTraversalGroup(
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < ProfileService.avatarCount; i++)
                    FocusCard(
                      borderRadius: 14,
                      onPressed: () => setState(() => _avatar = i),
                      semanticLabel: '${l.avatar} ${i + 1}',
                      child: Opacity(
                        opacity: i == _avatar ? 1 : 0.45,
                        child: ProfileAvatar(avatar: i, size: 56),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (canDelete) TextButton(onPressed: _delete, child: Text(l.deleteProfile)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _save, child: Text(l.save)),
      ],
    );
  }
}
