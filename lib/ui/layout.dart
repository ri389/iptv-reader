import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Side menu, categories and content next to each other: PC, TV, tablets. A
/// phone keeps its layout when turned, so nothing is lost on the way to full
/// screen and back.
bool isWide(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.width >= 800 && s.height >= 480;
}

enum AppTab { home, live, movies, series, search, library, settings }

/// The section on screen. Leaving a section stops what plays in it.
final visibleTabProvider = NotifierProvider<VisibleTab, AppTab>(VisibleTab.new);

class VisibleTab extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.home;

  void show(AppTab tab) => state = tab;
}

/// The player open inside a page, if any: back closes it before anything else.
final playerSlotProvider = Provider((ref) => PlayerSlot());

class PlayerSlot {
  VoidCallback? close;
}

/// Lets the shell's back button reach the pages opened inside a panel.
final panelKeyProvider = Provider.family<GlobalKey<NavigatorState>, ({int accountId, AppTab tab})>(
    (ref, arg) => GlobalKey(debugLabel: 'panel-${arg.tab.name}'));

/// The lighter surface that carries the content. Detail pages open inside it,
/// so the menu and the categories stay at hand.
class ContentPanel extends StatelessWidget {
  const ContentPanel({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState>? navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.surfaceContainerLow;
    return ClipRRect(
      borderRadius: const BorderRadius.only(topLeft: Radius.circular(22)),
      child: Theme(
        data: theme.copyWith(
          scaffoldBackgroundColor: color,
          appBarTheme: theme.appBarTheme.copyWith(backgroundColor: color),
        ),
        child: Material(
          color: color,
          child: Navigator(
            key: navigatorKey,
            // The arrows go on to the menu and the top bar (ERG-01).
            routeDirectionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
            pages: [
              MaterialPage<void>(key: const ValueKey('panel'), child: Material(color: color, child: child)),
            ],
            onDidRemovePage: (_) {},
          ),
        ),
      ),
    );
  }
}
