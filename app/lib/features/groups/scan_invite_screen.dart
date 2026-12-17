import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/invite/invite_qr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/spec.dart';

/// QR scanner for Join Group. Android asks for the camera only when this screen opens. A recognised invitation returns
/// its code to Join Group (which asks the backend to validate it); anything else is rejected on the spot.
class ScanInviteScreen extends StatefulWidget {
  const ScanInviteScreen({super.key});
  @override
  State<ScanInviteScreen> createState() => _ScanInviteScreenState();
}

class _ScanInviteScreenState extends State<ScanInviteScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  String? _rejected;
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final code = extractInviteCode(raw);
      if (code != null) {
        _done = true;
        context.pop(code);
        return;
      }
      setState(() => _rejected = 'That QR code isn’t a CHRISMA CHRIS invitation.');
    }
  }

  Widget _error(BuildContext context, MobileScannerException e) {
    final denied = e.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: AppColors.backgroundDefault,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AppIcon(denied ? 'camera' : 'alertCircle', size: 40, color: AppColors.accentGold),
          const Gap(16),
          Text(denied ? 'Camera access is off' : 'The camera couldn’t start', style: AppTypography.h3, textAlign: TextAlign.center),
          const Gap(8),
          Text(
            denied
                ? 'Allow the camera in Settings to scan, or go back and type the invitation code.'
                : 'Another app may be using it. Try again, or go back and type the invitation code.',
            style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const Gap(20),
          if (denied && !kIsWeb) CcButton('Open settings', icon: 'settings', onPressed: PlatformBridge.openAppSettings),
          if (!denied) CcButton('Try again', icon: 'refresh', onPressed: () => _controller.start()),
          const Gap(10),
          CcButton('Type the code instead', variant: BtnVariant.ghost, onPressed: () => context.pop()),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CcScaffold(
        title: 'Scan invitation',
        padBody: false,
        body: Column(children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              MobileScanner(
                controller: _controller,
                onDetect: _onDetect,
                errorBuilder: _error,
                placeholderBuilder: (context) => const ColoredBox(
                  color: AppColors.backgroundDefault,
                  child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(color: AppColors.accentGold),
                    Gap(12),
                    Text('Starting the camera…', style: AppTypography.bodyM),
                  ])),
                ),
              ),
              IgnorePointer(
                child: Center(
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.accentGold, width: 3),
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(children: [
              if (_rejected != null) ...[InfoBanner('alertCircle', _rejected!, tone: Tone.error), const Gap(12)],
              Text('Point the camera at the QR code on your organizer’s screen.',
                  textAlign: TextAlign.center, style: AppTypography.bodyM.copyWith(color: AppColors.textSecondary)),
              const Gap(12),
              CcButton('Type the code instead', variant: BtnVariant.ghost, onPressed: () => context.pop()),
            ]),
          ),
        ]),
      );
}
