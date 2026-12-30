import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/accounts/xtream_link.dart';
import '../../data/errors.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import '../link/link_screens.dart';

enum _Mode { xtream, m3u }

/// Welcome and add-account screen (CPT-01, CPT-02, CPT-04, CPT-09, SEC-03).
class AddAccountScreen extends ConsumerStatefulWidget {
  const AddAccountScreen({super.key, this.firstRun = false});

  final bool firstRun;

  @override
  ConsumerState<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends ConsumerState<AddAccountScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _url = TextEditingController();
  final _agent = TextEditingController();

  var _mode = _Mode.xtream;
  var _busy = false;
  double? _progress;
  String? _error;
  bool _obscure = true;
  bool _dismissedXtreamHint = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_server, _url]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _server, _user, _pass, _url, _agent]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isHttp {
    final text = (_mode == _Mode.xtream ? _server.text : _url.text).trim().toLowerCase();
    return text.startsWith('http://') || (_mode == _Mode.xtream && text.isNotEmpty && !text.contains('://'));
  }

  XtreamLink? get _xtreamInM3u => _mode == _Mode.m3u ? XtreamLink.parse(_url.text) : null;

  void _switchToXtream(XtreamLink link) {
    setState(() {
      _mode = _Mode.xtream;
      _server.text = link.server;
      _user.text = link.username;
      _pass.text = link.password;
    });
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    final service = ref.read(accountServiceProvider);
    final agent = _agent.text.trim().isEmpty ? null : _agent.text.trim();
    try {
      final int id;
      if (_mode == _Mode.xtream) {
        id = await service.addXtream(
          name: _name.text,
          server: _server.text,
          username: _user.text,
          password: _pass.text,
          userAgent: agent,
        );
        // SYN-01: the catalog downloads in the background, the app stays usable.
        unawaited(ref.read(syncServiceProvider).sync(id));
      } else {
        id = await service.addM3u(
          name: _name.text,
          url: _url.text,
          userAgent: agent,
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
        );
      }
      await setActiveAccount(ref, id);
      if (!mounted) return;
      if (!widget.firstRun) Navigator.of(context).pop();
    } catch (e, st) {
      debugPrint('Add account failed: ${describeError(e)}\n$st');
      if (mounted) setState(() => _error = failureMessage(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final xtreamHint = _dismissedXtreamHint ? null : _xtreamInM3u;
    String? required(String? v) => v == null || v.trim().isEmpty ? l.fieldRequired : null;

    return Scaffold(
      appBar: widget.firstRun ? null : AppBar(title: Text(l.addAccountTitle)),
      body: SafeArea(
        child: Center(
          // The scroll view spans the window so its scrollbar sits on the edge.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 512),
                child: Form(
                  key: _form,
                  child: FocusTraversalGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.firstRun) ...[
                          Icon(Icons.play_circle_fill_rounded, size: 72, color: theme.colorScheme.primary),
                          const SizedBox(height: 12),
                          Text(l.welcomeTitle, textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                          const SizedBox(height: 8),
                          Text(l.welcomeSubtitle, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                          const SizedBox(height: 24),
                        ],
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => openLinkScreen(context, ref),
                          icon: const Icon(Icons.qr_code_scanner),
                          label: Text(ref.watch(isLinkHostProvider) ? l.linkWithPhone : l.linkScan),
                          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                        ),
                        const SizedBox(height: 20),
                        SegmentedButton<_Mode>(
                          segments: [
                            ButtonSegment(value: _Mode.xtream, label: Text(l.tabXtream), icon: const Icon(Icons.dns_outlined)),
                            ButtonSegment(value: _Mode.m3u, label: Text(l.tabM3u), icon: const Icon(Icons.link)),
                          ],
                          selected: {_mode},
                          onSelectionChanged: _busy ? null : (s) => setState(() => _mode = s.first),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _name,
                          enabled: !_busy,
                          decoration: InputDecoration(labelText: l.fieldAccountName),
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 16),
                        if (_mode == _Mode.xtream) ...[
                          TextFormField(
                            controller: _server,
                            enabled: !_busy,
                            autofocus: !widget.firstRun,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            decoration: InputDecoration(labelText: l.fieldServer, hintText: l.fieldServerHint),
                            validator: required,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _user,
                            enabled: !_busy,
                            autocorrect: false,
                            decoration: InputDecoration(labelText: l.fieldUsername),
                            validator: required,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _pass,
                            enabled: !_busy,
                            obscureText: _obscure,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: l.fieldPassword,
                              suffixIcon: IconButton(
                                tooltip: l.fieldPassword,
                                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: required,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ] else ...[
                          TextFormField(
                            controller: _url,
                            enabled: !_busy,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            maxLines: 3,
                            minLines: 1,
                            decoration: InputDecoration(labelText: l.fieldM3uUrl),
                            validator: required,
                          ),
                          if (xtreamHint != null) ...[
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l.xtreamDetected),
                                    const SizedBox(height: 8),
                                    Wrap(spacing: 8, runSpacing: 8, children: [
                                      TvButton(label: l.useXtream, primary: true, onPressed: () => _switchToXtream(xtreamHint)),
                                      TvButton(
                                          label: l.keepM3u, onPressed: () => setState(() => _dismissedXtreamHint = true)),
                                    ]),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 16),
                        ExpansionTile(
                          title: Text(l.fieldUserAgent),
                          tilePadding: EdgeInsets.zero,
                          children: [
                            TextFormField(
                              controller: _agent,
                              enabled: !_busy,
                              autocorrect: false,
                              decoration: InputDecoration(labelText: l.fieldUserAgent),
                            ),
                          ],
                        ),
                        if (_isHttp) ...[
                          const SizedBox(height: 8),
                          Row(children: [
                            Icon(Icons.lock_open, color: theme.colorScheme.tertiary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(child: Text(l.httpWarning, style: theme.textTheme.bodySmall)),
                          ]),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                          ),
                        ],
                        const SizedBox(height: 24),
                        if (_busy)
                          Column(children: [
                            LinearProgressIndicator(value: _progress),
                            const SizedBox(height: 8),
                            Text(_progress == null ? l.checking : l.importing((_progress! * 100).round())),
                          ])
                        else
                          TvButton(label: l.connect, primary: true, icon: Icons.login, onPressed: _submit),
                        const SizedBox(height: 24),
                        Text(l.legalNotice, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
