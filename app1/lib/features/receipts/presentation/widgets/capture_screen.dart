
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/icons.dart';

/// The receipt camera: a live viewfinder with a guide frame, flash (Off / Auto / On), shutter,
/// Gallery and Manual. [testShot] replaces the camera in tests and previews, where there is none.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.onPhoto,
    required this.onGallery,
    required this.onManual,
    this.testShot,
  });
  final ValueChanged<Uint8List> onPhoto;
  final VoidCallback onGallery, onManual;
  final Future<Uint8List?> Function()? testShot;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

enum _Cam { starting, ready, denied, none }

class _CaptureScreenState extends State<CaptureScreen> with WidgetsBindingObserver {
  CameraController? _cam;
  _Cam _state = _Cam.starting;
  FlashMode _flash = FlashMode.auto;
  bool _busy = false;

  static const _flashModes = [FlashMode.off, FlashMode.auto, FlashMode.always];

  @override
  void initState() {
    super.initState();
    if (widget.testShot != null) {
      _state = _Cam.ready;
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cam?.dispose();
    super.dispose();
  }

  // The camera is released while the app is in the background and reopened on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.inactive) {
      _cam?.dispose();
      _cam = null;
    } else if (s == AppLifecycleState.resumed && _cam == null && _state != _Cam.none) {
      _start();
    }
  }

  Future<void> _start() async {
    setState(() => _state = _Cam.starting);
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        if (mounted) setState(() => _state = _Cam.none);
        return;
      }
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      // ~1080p keeps small print sharp and the upload well under the server's 8 MB limit.
      final cam = CameraController(back, ResolutionPreset.veryHigh,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await cam.initialize();
      if (!kIsWeb) await cam.setFlashMode(_flash).catchError((_) {});
      if (!mounted) return cam.dispose();
      setState(() {
        _cam = cam;
        _state = _Cam.ready;
      });
    } on CameraException catch (e) {
      if (mounted) setState(() => _state = e.code.contains('Access') || e.code == 'cameraPermission' ? _Cam.denied : _Cam.none);
    } catch (_) {
      if (mounted) setState(() => _state = _Cam.none);
    }
  }

  Future<void> _cycleFlash() async {
    final next = _flashModes[(_flashModes.indexOf(_flash) + 1) % _flashModes.length];
    setState(() => _flash = next);
    await _cam?.setFlashMode(next).catchError((_) {});
  }

  Future<void> _shoot() async {
    if (_busy || _state != _Cam.ready) return;
    setState(() => _busy = true);
    try {
      final bytes = widget.testShot != null
          ? await widget.testShot!()
          : await (await _cam!.takePicture()).readAsBytes();
      if (bytes != null && mounted) widget.onPhoto(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't take the photo. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canFlash = _cam != null && !kIsWeb;
    return Scaffold(
      backgroundColor: AppColors.dark,
      body: SafeArea(
        child: Column(
          children: [
            DarkHeader(
              title: 'Scan receipt',
              leading: darkIconButton('close', 'Close', () => Navigator.maybePop(context)),
              trailing: canFlash
                  ? _FlashButton(mode: _flash, onTap: _cycleFlash)
                  : null,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: ColoredBox(color: const Color(0xFF232B26), child: _viewfinder()),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _state == _Cam.denied || _state == _Cam.none
                  ? 'You can still pick a photo or add items by hand'
                  : 'Fit the whole receipt in the frame, total included',
              textAlign: TextAlign.center,
              style: AppText.bodyS.copyWith(color: AppColors.onBrand.withValues(alpha: .75)),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _side('image', 'Gallery', widget.onGallery),
                _Shutter(enabled: _state == _Cam.ready && !_busy, busy: _busy, onTap: _shoot),
                _side('edit', 'Manual', widget.onManual),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _viewfinder() => switch (_state) {
    _Cam.starting => const Center(child: CircularProgressIndicator(color: AppColors.onBrand)),
    _Cam.denied => _NoCamera(
      title: 'Simpan needs the camera to scan receipts',
      body: kIsWeb
          ? 'Allow the camera for this site in your browser, then try again.'
          : defaultTargetPlatform == TargetPlatform.iOS
          ? 'Turn on Camera for Simpan in Settings.'
          : 'Allow the camera when asked, or turn it on in Settings › Apps › Simpan › Permissions.',
      action: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS ? 'Open Settings' : 'Try again',
      onAction: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? () => launchUrl(Uri.parse('app-settings:'))
          : _start,
    ),
    _Cam.none => const _NoCamera(
      title: 'No camera found',
      body: 'Pick a photo of the receipt from your gallery instead.',
    ),
    _Cam.ready => Stack(
      fit: StackFit.expand,
      children: [
        if (_cam != null)
          // Fill the box like a camera app: crop the preview rather than letterbox it.
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: _cam!.value.previewSize?.height ?? 1080,
              height: _cam!.value.previewSize?.width ?? 1920,
              child: CameraPreview(_cam!),
            ),
          ),
        const IgnorePointer(child: CustomPaint(painter: _GuideFrame())),
      ],
    ),
  };

  // The label under the button is tappable too, as people expect.
  Widget _side(String icon, String label, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        darkIconButton(icon, label, onTap),
        const SizedBox(height: 6),
        ExcludeSemantics(child: Text(label, style: AppText.labelS.copyWith(color: AppColors.onBrand))),
      ],
    ),
  );
}

/// Corner brackets around a receipt-shaped area (taller than wide), centred in the viewfinder.
class _GuideFrame extends CustomPainter {
  const _GuideFrame();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .74, h = (size.height * .82).clamp(0.0, w * 1.7);
    final r = Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h);
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const len = 28.0;
    for (final (c, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas
        ..drawLine(c, c + Offset(len * dx, 0), p)
        ..drawLine(c, c + Offset(0, len * dy), p);
    }
  }

  @override
  bool shouldRepaint(_GuideFrame old) => false;
}

class _FlashButton extends StatelessWidget {
  const _FlashButton({required this.mode, required this.onTap});
  final FlashMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = switch (mode) { FlashMode.off => 'Off', FlashMode.auto => 'Auto', _ => 'On' };
    return Semantics(
      button: true,
      label: 'Flash $label. Change flash',
      excludeSemantics: true,
      child: Material(
        color: mode == FlashMode.off ? Colors.white.withValues(alpha: .12) : AppColors.onBrand,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            height: 44,
            width: 76,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon('flash', size: 16, color: mode == FlashMode.off ? AppColors.onBrand : AppColors.dark),
                const SizedBox(width: 4),
                Text(label,
                    style: AppText.labelM.copyWith(color: mode == FlashMode.off ? AppColors.onBrand : AppColors.dark)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.enabled, required this.busy, required this.onTap});
  final bool enabled, busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Take photo',
    button: true,
    enabled: enabled,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        opacity: enabled || busy ? 1 : .35,
        duration: const Duration(milliseconds: 150),
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.onBrand, width: 4),
          ),
          padding: const EdgeInsets.all(5),
          child: AnimatedScale(
            scale: busy ? .82 : 1,
            duration: const Duration(milliseconds: 120),
            child: const DecoratedBox(
              decoration: BoxDecoration(color: AppColors.onBrand, shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    ),
  );
}

class _NoCamera extends StatelessWidget {
  const _NoCamera({required this.title, required this.body, this.action, this.onAction});
  final String title, body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), shape: BoxShape.circle),
            child: const Center(child: AppIcon('scan', size: 28, color: AppColors.onBrand)),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: AppText.titleS.copyWith(color: AppColors.onBrand)),
          const SizedBox(height: 6),
          Text(body,
              textAlign: TextAlign.center,
              style: AppText.bodyM.copyWith(color: AppColors.onBrand.withValues(alpha: .75))),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
              child: Text(action!),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The dark screens' header: one slot each side and the title centred between them, so the
/// title sits in the same place on the camera, confirm and reading screens.
class DarkHeader extends StatelessWidget {
  const DarkHeader({super.key, required this.title, this.leading, this.trailing});
  final String title;
  final Widget? leading, trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(title, style: AppText.titleS.copyWith(color: AppColors.onBrand)),
          if (leading != null) Align(alignment: Alignment.centerLeft, child: leading),
          if (trailing != null) Align(alignment: Alignment.centerRight, child: trailing),
        ],
      ),
    ),
  );
}

Widget darkIconButton(String icon, String label, VoidCallback onTap) => Semantics(
  label: label,
  button: true,
  excludeSemantics: true,
  child: Material(
    color: Colors.white.withValues(alpha: .12),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox.square(
        dimension: 44,
        child: Center(child: AppIcon(icon, size: 20, color: AppColors.onBrand)),
      ),
    ),
  ),
);
