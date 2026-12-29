import 'package:material_ui/material_ui.dart';

import '../data/errors.dart';
import '../l10n/app_localizations.dart';
import 'focus.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Names the cause of a failure (CPT-09).
String failureMessage(AppLocalizations l, Object error) {
  if (error is SourceFailure) {
    return switch (error.kind) {
      SourceFailureKind.invalidCredentials => l.errorInvalidCredentials,
      SourceFailureKind.unreachable => l.errorUnreachable,
      SourceFailureKind.expired => l.errorExpired,
      SourceFailureKind.invalidList => l.errorInvalidList,
      SourceFailureKind.timeout => l.errorTimeout,
      SourceFailureKind.unknown => _unknown(l, error),
    };
  }
  return _unknown(l, error);
}

String _unknown(AppLocalizations l, Object error) {
  final code = errorCode(error);
  return code == null ? l.errorUnknown : l.errorUnknownCode(code);
}

String failureKindMessage(AppLocalizations l, String? kindName) {
  final kind = SourceFailureKind.values.where((k) => k.name == kindName).firstOrNull;
  return failureMessage(l, SourceFailure(kind ?? SourceFailureKind.unknown));
}

String formatClock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String formatTimeOfDay(BuildContext context, DateTime t) =>
    MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(t), alwaysUse24HourFormat: true);

/// Network image decoded at its display size to save memory (PER-08).
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.placeholderIcon});

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final IconData? placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: width,
      height: height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(placeholderIcon ?? Icons.image_outlined, color: scheme.onSurfaceVariant),
    );
    final u = url;
    if (u == null || u.isEmpty) return placeholder;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = width == null ? null : (width! * dpr).round();
    return Image.network(
      u,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheW,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : placeholder,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
              ),
            ),
            ?trailing,
          ],
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.icon = Icons.inbox_outlined, this.action});

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      );
}

/// A titled horizontal row of cards, virtualised (PER-06).
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.title,
    required this.itemCount,
    required this.itemBuilder,
    this.height = 220,
    this.itemWidth = 140,
  });

  final String title;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double height;
  final double itemWidth;

  @override
  Widget build(BuildContext context) {
    if (itemCount == 0) return const SizedBox.shrink();
    return FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title),
          SizedBox(
            height: height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              itemCount: itemCount,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (c, i) => SizedBox(width: itemWidth, child: itemBuilder(c, i)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Poster with a caption underneath, used for films and series.
class PosterTile extends StatelessWidget {
  const PosterTile({
    super.key,
    required this.title,
    required this.image,
    required this.onPressed,
    this.onLongPress,
    this.progress,
    this.badge,
    this.autofocus = false,
  });

  final String title;
  final String? image;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final double? progress;
  final IconData? badge;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return FocusCard(
      autofocus: autofocus,
      onPressed: onPressed,
      onLongPress: onLongPress,
      semanticLabel: title,
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          fit: StackFit.expand,
          children: [
            NetImage(image, width: c.maxWidth, placeholderIcon: Icons.movie_outlined),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                  ),
                ),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (badge != null)
              Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(radius: 14, backgroundColor: Colors.black54, child: Icon(badge, size: 16)),
              ),
            if (progress != null && progress! > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(value: progress, minHeight: 4),
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirmDialog(BuildContext context, {required String message, required String confirmLabel}) async {
  final l = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), autofocus: true, child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(confirmLabel)),
      ],
    ),
  );
  return ok ?? false;
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
}
