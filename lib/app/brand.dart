import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SyncLogo extends StatelessWidget {
  const SyncLogo({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _LogoPainter()),
  );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96, size.height / 96);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 96, 96),
        const Radius.circular(24),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff1671e8), Color(0xff0042a8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTWH(0, 0, 96, 96)),
    );
    final white = Paint()
      ..color = const Color(0xfff6fbff)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final wire = Path()
      ..moveTo(26, 57)
      ..lineTo(44, 36)
      ..quadraticBezierTo(48, 32, 52, 36)
      ..lineTo(63, 47)
      ..moveTo(33, 49)
      ..lineTo(44, 60)
      ..quadraticBezierTo(48, 64, 52, 60)
      ..lineTo(71, 39);
    canvas.drawPath(wire, white);
    canvas.drawCircle(
      const Offset(72, 38),
      6,
      Paint()..color = const Color(0xffa9dcff),
    );
    canvas.drawCircle(
      const Offset(25, 58),
      5,
      Paint()..color = const Color(0xfff6fbff),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Uses the native platform sans (San Francisco on Apple platforms); the
// tighter tracking and selective emphasis carry the style over to Android.
ThemeData syncTheme() {
  const canvas = Color(0xff08090c);
  const panel = Color(0xff141820);
  const stroke = Color(0xff2a3240);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff287bff),
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xff79b4ff),
        onPrimary: const Color(0xff071c3b),
        primaryContainer: const Color(0xff142d52),
        onPrimaryContainer: const Color(0xffcde2ff),
        secondary: const Color(0xff89c7ff),
        secondaryContainer: const Color(0xff192c44),
        onSecondaryContainer: const Color(0xffcde2ff),
        tertiary: const Color(0xff94d0ff),
        tertiaryContainer: const Color(0xff223244),
        onTertiaryContainer: const Color(0xffd5ebff),
        surface: panel,
        surfaceContainerLowest: canvas,
        surfaceContainerLow: const Color(0xff0f1218),
        surfaceContainer: panel,
        surfaceContainerHigh: const Color(0xff181f29),
        surfaceContainerHighest: const Color(0xff202936),
        surfaceTint: Colors.transparent,
        onSurface: const Color(0xfff4f7fc),
        onSurfaceVariant: const Color(0xffaab7c9),
        outline: const Color(0xff687a93),
        outlineVariant: stroke,
      );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final type = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: canvas,
    textTheme: type.copyWith(
      displaySmall: type.displaySmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -1.25,
        height: 1.08,
      ),
      headlineMedium: type.headlineMedium?.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.05,
        height: 1.12,
      ),
      headlineSmall: type.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.65,
      ),
      titleLarge: type.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.42,
      ),
      titleMedium: type.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -.22,
      ),
      bodyLarge: type.bodyLarge?.copyWith(letterSpacing: 0, height: 1.45),
      bodyMedium: type.bodyMedium?.copyWith(letterSpacing: 0, height: 1.43),
      bodySmall: type.bodySmall?.copyWith(letterSpacing: .1, height: 1.35),
      labelLarge: type.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: .03,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: Color(0xfff4f7fc),
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    cardTheme: CardThemeData(
      color: panel,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: stroke),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: stroke),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    chipTheme: ChipThemeData(
      side: const BorderSide(color: stroke),
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 70,
      elevation: 0,
      backgroundColor: const Color(0xff10141b),
      indicatorColor: scheme.primaryContainer,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
