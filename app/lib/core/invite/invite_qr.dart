// Invitation QR codes. The QR carries ONLY the invitation code inside the app's own link
// (com.chrismachris.game://app/join?invite=SNOW-4827): no user data, names, secret identities, tokens or keys, and no
// website. Whatever is scanned is still validated by the backend (preview_invitation / join_group).
import 'share_stub.dart' if (dart.library.js_interop) 'share_web.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import '../theme/app_colors.dart';

final _codeRe = RegExp(r'^[A-Z0-9]{4}-[0-9]{4}$');

/// The deep link encoded in an invitation QR. `invite` (not `code`) so the Supabase auth link handler ignores it.
String inviteLink(String code) => 'com.chrismachris.game://app/join?invite=${Uri.encodeQueryComponent(code)}';

/// Accepts what a QR scan or a paste may contain: a bare code ("snow-4827") or this app's invitation link.
/// Returns the normalised code, or null for anything else (other apps' links, websites, junk).
String? extractInviteCode(String raw) {
  final t = raw.trim();
  final bare = t.toUpperCase();
  if (_codeRe.hasMatch(bare)) return bare;
  final uri = Uri.tryParse(t);
  if (uri == null || uri.scheme != 'com.chrismachris.game' || uri.host != 'app' || uri.path != '/join') return null;
  final code = (uri.queryParameters['invite'] ?? '').trim().toUpperCase();
  return _codeRe.hasMatch(code) ? code : null;
}

QrImage _image(String code) =>
    QrImage(QrCode(payload: QrPayload.fromString(inviteLink(code)), errorCorrectLevel: QrErrorCorrectLevel.medium));

/// Draws the invitation QR (dark modules on warm ivory, 4-module quiet zone) like the Figma invitation card.
class InviteQr extends StatelessWidget {
  const InviteQr({super.key, required this.code, this.size = 96});
  final String code;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'QR code for invitation $code',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: AppColors.textPrimary, borderRadius: BorderRadius.circular(12)),
          padding: EdgeInsets.all(size * 0.06),
          child: CustomPaint(painter: _QrPainter(_image(code))),
        ),
      );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.qr);
  final QrImage qr;
  @override
  void paint(Canvas canvas, Size size) => _paintModules(canvas, qr, size.shortestSide, Offset.zero);
  @override
  bool shouldRepaint(_QrPainter old) => old.qr != qr;
}

void _paintModules(Canvas canvas, QrImage qr, double side, Offset origin) {
  final n = qr.moduleCount;
  final cell = side / n;
  final paint = Paint()..color = const Color(0xFF0B1A14);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (qr.isDark(y, x)) {
        canvas.drawRect(Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell, cell + 0.5, cell + 0.5), paint);
      }
    }
  }
}

/// A shareable PNG (ivory card, QR, code underneath) rendered without any widget on screen.
Future<Uint8List> invitePng(String code, {int px = 720}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final w = px.toDouble(), h = px * 1.18;
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFFF4ECDD));
  final qrSide = w * 0.78;
  _paintModules(c, _image(code), qrSide, Offset((w - qrSide) / 2, w * 0.08));
  final tp = TextPainter(
    text: TextSpan(text: code, style: TextStyle(color: const Color(0xFF0B1A14), fontSize: w * 0.075, fontWeight: FontWeight.w700, letterSpacing: 4)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: w);
  tp.paint(c, Offset((w - tp.width) / 2, w * 0.08 + qrSide + w * 0.05));
  final img = await rec.endRecording().toImage(w.round(), h.round());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Android share sheet and app settings through the app's own platform channel (see MainActivity.kt).
abstract final class PlatformBridge {
  static const _ch = MethodChannel('chrisma/platform');

  static String inviteText(String code, String groupName) =>
      'Join "$groupName" on CHRISMA CHRIS: open the app → Join a group → enter $code (or scan the QR code).';

  static Future<void> shareInvite({required String code, required String groupName, bool withQr = true}) async {
    final text = inviteText(code, groupName);
    if (kIsWeb) {
      final link = Uri.base.replace(fragment: '/join?invite=$code');
      return shareWeb('Join "$groupName" on CHRISMA CHRIS. Invite code: $code\n$link');
    }
    if (withQr) {
      await _ch.invokeMethod('shareImage', {'png': await invitePng(code), 'text': text, 'title': 'Share invitation'});
    } else {
      await _ch.invokeMethod('shareText', {'text': text, 'subject': 'CHRISMA CHRIS invitation', 'title': 'Share invitation'});
    }
  }

  static Future<void> openAppSettings() => _ch.invokeMethod('openAppSettings');
}
