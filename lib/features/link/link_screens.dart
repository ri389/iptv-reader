import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr/qr.dart';

import '../../app/providers.dart';
import '../../data/errors.dart';
import '../../data/link/link_protocol.dart';
import '../../data/link/link_service.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import 'scan_frame.dart';

/// Opens the QR code on a PC or a TV, the scanner on a phone (CPT-10).
Future<void> openLinkScreen(BuildContext context, WidgetRef ref) {
  final host = ref.read(isLinkHostProvider);
  return Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => host ? const LinkCodeScreen() : const LinkScanScreen()));
}

String _failureText(AppLocalizations l, Object error) => switch (error) {
      LinkFailure(kind: LinkFailureKind.unreachable) => l.linkErrorUnreachable,
      LinkFailure(kind: LinkFailureKind.expired) => l.linkExpired,
      _ => l.linkErrorInvalid,
    };

/// PC and TV side: shows the code and waits for the phone.
class LinkCodeScreen extends ConsumerStatefulWidget {
  const LinkCodeScreen({super.key});

  @override
  ConsumerState<LinkCodeScreen> createState() => _LinkCodeScreenState();
}

class _LinkCodeScreenState extends ConsumerState<LinkCodeScreen> {
  late final LinkService _service = ref.read(linkServiceProvider);
  StreamSubscription<void>? _paired;
  Timer? _tick;
  Timer? _leave;
  PairingCode? _code;
  DateTime? _expiresAt;
  String? _linkedName;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _paired = _service.paired.listen((d) {
      setState(() => _linkedName = d.name);
      _leave = Timer(const Duration(seconds: 3), () {
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    unawaited(_open());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _leave?.cancel();
    _paired?.cancel();
    unawaited(_service.closePairing());
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final (code, expiresAt) = await _service.openPairing();
      if (!mounted) return;
      setState(() {
        _code = code;
        _expiresAt = expiresAt;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Pairing not opened: ${describeError(e)}');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final left = _expiresAt?.difference(DateTime.now()) ?? Duration.zero;
    final expired = _code != null && left <= Duration.zero;
    final time = '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';

    Widget content;
    if (_linkedName != null) {
      content = Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_circle, size: 72, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(l.linkDone(_linkedName!), textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        ),
        const SizedBox(height: 8),
        Text(l.linkDoneDetail, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
      ]);
    } else if (_failed) {
      content = Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.wifi_off, size: 56, color: theme.colorScheme.error),
        const SizedBox(height: 16),
        Text(l.linkNoNetwork, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        TvButton(label: l.retry, primary: true, autofocus: true, icon: Icons.refresh, onPressed: _open),
      ]);
    } else {
      final code = Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
          dimension: 280,
          child: _code == null
              ? const Center(child: CircularProgressIndicator())
              : expired
                  ? Center(
                      child: TvButton(
                          label: l.linkNewCode, primary: true, autofocus: true, icon: Icons.refresh, onPressed: _open))
                  : QrView(_code!.encode()),
        ),
        const SizedBox(height: 12),
        Text(expired ? l.linkExpired : (_code == null ? '' : l.linkValidFor(time)), style: theme.textTheme.bodyMedium),
      ]);
      final steps = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (final (i, text) in [l.linkStep1, l.linkStep2, l.linkStep3].indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text('${i + 1}',
                    style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(text, style: theme.textTheme.titleMedium?.copyWith(height: 1.4))),
            ]),
          ),
        if (Platform.isWindows)
          Text(l.linkFirewall,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ]);
      content = LayoutBuilder(
        builder: (_, c) => c.maxWidth < 700
            ? Column(mainAxisSize: MainAxisSize.min, children: [code, const SizedBox(height: 32), steps])
            : Row(children: [code, const SizedBox(width: 56), Expanded(child: steps)]),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.linkWithPhone)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 840), child: content)),
          ),
        ),
      ),
    );
  }
}

/// A QR code, always dark on white with its quiet zone so any camera reads it.
class QrView extends StatelessWidget {
  const QrView(this.data, {super.key});

  final String data;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'QR code',
        image: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: CustomPaint(
            size: Size.infinite,
            painter: _QrPainter(data),
          ),
        ),
      );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data)
      : _image = QrImage(
            QrCode(payload: QrPayload.fromString(data), errorCorrectLevel: QrErrorCorrectLevel.medium));

  final String data;
  final QrImage _image;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final n = _image.moduleCount;
    // Whole-pixel modules, no antialiasing: no thin lines between squares.
    final module = size.shortestSide / (n + 8);
    final origin = Offset((size.width - module * n) / 2, (size.height - module * n) / 2);
    final dark = Path();
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (_image.isDark(y, x)) {
          dark.addRect(Rect.fromLTWH(origin.dx + x * module, origin.dy + y * module, module, module));
        }
      }
    }
    canvas.drawPath(
        dark,
        Paint()
          ..color = Colors.black
          ..isAntiAlias = false);
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}

/// Phone side: reads the code, asks for a confirmation, then links.
class LinkScanScreen extends ConsumerStatefulWidget {
  const LinkScanScreen({super.key});

  @override
  ConsumerState<LinkScanScreen> createState() => _LinkScanScreenState();
}

class _LinkScanScreenState extends ConsumerState<LinkScanScreen> {
  final _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionTimeoutMs: 100);
  bool _handling = false;
  bool _linking = false;
  String? _error;

  /// Last code seen: where it is in the camera image, and whether it is ours.
  ({List<Offset> corners, Size camera, bool ours})? _seen;
  Timer? _lost;

  @override
  void dispose() {
    _lost?.cancel();
    unawaited(_camera.dispose());
    super.dispose();
  }

  /// Frames the code, and lets go shortly after it leaves the picture.
  void _track(Barcode barcode, Size camera, {required bool ours}) {
    setState(() => _seen = (corners: barcode.corners, camera: camera, ours: ours));
    _lost?.cancel();
    _lost = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seen = null);
    });
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (!mounted || capture.barcodes.isEmpty) return;
    Barcode seen = capture.barcodes.first;
    PairingCode? code;
    for (final b in capture.barcodes) {
      code = PairingCode.parse(b.rawValue ?? '');
      if (code != null) {
        seen = b;
        break;
      }
    }
    _track(seen, capture.size, ours: code != null);
    if (code == null || _handling || _error != null) return;
    _handling = true;
    final l = context.l10n;
    unawaited(HapticFeedback.mediumImpact());
    // Long enough to see the frame close on the code.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    // Credentials are about to leave the phone: the user decides.
    final ok = await confirmDialog(context, message: l.linkConfirm(code.name), confirmLabel: l.linkConfirmAction);
    if (!mounted) return;
    if (!ok) return Navigator.of(context).pop();
    setState(() => _linking = true);
    try {
      final device = await ref.read(linkServiceProvider).pair(code);
      if (!mounted) return;
      showMessage(context, l.linkDone(device.name));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      debugPrint('Linking failed: ${describeError(e)}');
      if (mounted) setState(() => _error = _failureText(l, e));
    } finally {
      _handling = false;
      if (mounted) setState(() => _linking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final seen = _seen;
    final hint = seen == null ? l.linkScanHint : (seen.ours ? l.linkCodeFound : l.linkCodeForeign);
    return Scaffold(
      appBar: AppBar(title: Text(l.linkScanTitle)),
      body: Stack(fit: StackFit.expand, children: [
        MobileScanner(
          controller: _camera,
          onDetect: _onDetect,
          errorBuilder: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 160),
              child: Text(l.linkCameraDenied, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            ),
          ),
          overlayBuilder: (_, c) => ScanFrame(
            corners: seen == null ? null : cornersOnView(seen.corners, seen.camera, c.biggest),
            state: seen == null
                ? ScanFrameState.searching
                : (seen.ours ? ScanFrameState.found : ScanFrameState.rejected),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Semantics(
                liveRegion: true,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (_linking) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    _linking ? l.linkInProgress : (_error ?? hint),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: _error == null || _linking ? null : theme.colorScheme.error),
                  ),
                  if (_error != null && !_linking) ...[
                    const SizedBox(height: 12),
                    TvButton(
                      label: l.retry,
                      primary: true,
                      icon: Icons.refresh,
                      onPressed: () => setState(() => _error = null),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
