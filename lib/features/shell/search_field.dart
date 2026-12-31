import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../ui/layout.dart';
import '../../ui/remote_field.dart';
import '../../ui/widgets.dart';

/// Search shared by every section, at the top of the screen. It covers the
/// current section until the label in front of the text is removed.
class SearchField extends ConsumerStatefulWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.scopeLabel,
    required this.onRemoveScope,
    required this.onQuery,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Section the search is limited to; null when it covers everything.
  final String? scopeLabel;
  final VoidCallback onRemoveScope;
  final ValueChanged<String> onQuery;
  final VoidCallback onClear;

  @override
  ConsumerState<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<SearchField> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) widget.onQuery(text);
    });
  }

  void _clear() {
    _debounce?.cancel();
    widget.onClear();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final wide = isWide(context);
    final keyboard = wide && !ref.watch(isTvProvider);
    final scope = widget.scopeLabel;

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _clear},
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => RemoteField(
          focusNode: widget.focusNode,
          builder: (node, _) => TextField(
            focusNode: node,
            controller: widget.controller,
            onChanged: _onChanged,
            onSubmitted: widget.onQuery,
            // On a phone, touching the results puts the keyboard away.
            onTapOutside: wide ? null : (_) => widget.focusNode.unfocus(),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              hintText: scope == null ? l.searchHint : l.navSearch,
              prefixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Icon(Icons.search, size: 22),
                  ),
                  if (scope != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: InputChip(
                        label: Text(scope),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        // The cross alone is too small for a finger.
                        onPressed: wide ? null : widget.onRemoveScope,
                        onDeleted: widget.onRemoveScope,
                        deleteIcon: const Icon(Icons.close, size: 16),
                        deleteButtonTooltipMessage: l.everywhere,
                      ),
                    ),
                ],
              ),
              suffixIcon: widget.controller.text.isNotEmpty
                  ? IconButton(tooltip: l.close, icon: const Icon(Icons.close, size: 20), onPressed: _clear)
                  : keyboard
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                        ),
                        child: Text('Ctrl+K', style: theme.textTheme.labelMedium),
                      ),
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(minHeight: 40),
            ),
        ),
        ),
      ),
    );
  }
}
