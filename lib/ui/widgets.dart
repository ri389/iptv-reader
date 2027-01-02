import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../data/catalog/display_name.dart';
import '../data/errors.dart';
import '../data/images/image_store.dart';
import '../l10n/app_localizations.dart';
import 'cached_image.dart';
import 'focus.dart';

export '../data/catalog/display_name.dart' show splitDisplayName, episodeTitle, DisplayName;

/// Side margin of screen content: tighter on phones.
double pageGutter(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? 16 : 24;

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

/// The time of day, kept up to date.
class CurrentTime extends StatefulWidget {
  const CurrentTime({super.key, this.style});

  final TextStyle? style;

  @override
  State<CurrentTime> createState() => _CurrentTimeState();
}

class _CurrentTimeState extends State<CurrentTime> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  /// Until the next minute begins.
  void _wait() {
    final now = DateTime.now();
    _timer = Timer(Duration(milliseconds: 60050 - now.second * 1000 - now.millisecond), () {
      setState(() {});
      _wait();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(formatTimeOfDay(context, DateTime.now()), style: widget.style);
}

/// Network image decoded at its display size to save memory (PER-08).
class NetImage extends ConsumerWidget {
  const NetImage(this.url, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.placeholderIcon});

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final IconData? placeholderIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    final cacheW = width == null || !width!.isFinite ? null : (width! * dpr).round();
    // Backgrounds have no width of their own: 1000 pixels are plenty.
    final sized = sizedImageUrl(u, pixels: cacheW ?? 1000, light: ref.watch(dataSaverProvider).value ?? false);
    return Image(
      image: ResizeImage.resizeIfNeeded(cacheW, null, CachedImage(sized, fallback: u)),
      width: width,
      height: height,
      fit: fit,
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
        padding: EdgeInsets.fromLTRB(pageGutter(context), 20, pageGutter(context), 10),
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
              padding: EdgeInsets.symmetric(horizontal: pageGutter(context), vertical: 8),
              itemCount: itemCount,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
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
    final name = splitDisplayName(title);
    return FocusCard(
      autofocus: autofocus,
      onPressed: onPressed,
      onLongPress: onLongPress,
      semanticLabel: name.title,
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          fit: StackFit.expand,
          children: [
            NetImage(image, width: c.maxWidth, placeholderIcon: Icons.movie_outlined),
            // A scrim tall and dark enough to keep the caption readable over
            // posters that carry their own lettering.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 0.75, 1],
                  colors: [Colors.transparent, Color(0xB3000000), Color(0xF2000000)],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: progress != null && progress! > 0 ? 12 : 10,
              child: Text(
                name.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
            if (name.tag != null) Positioned(top: 8, left: 8, child: TagBadge(name.tag!)),
            if (badge != null)
              Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.black54,
                  child: Icon(badge, size: 16, color: Colors.white),
                ),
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

/// The provider's language or bouquet marker ("FR", "C+ RÉU"), kept small.
class TagBadge extends StatelessWidget {
  const TagBadge(this.tag, {super.key, this.onImage = true});

  final String tag;
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: onImage ? const Color(0xCC000000) : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        tag,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: onImage ? Colors.white : scheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Number of entries, in a small pill.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Title of a main screen, above its content.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(pageGutter(context), 16, pageGutter(context), 4),
        child: Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          ?trailing,
        ]),
      );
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
