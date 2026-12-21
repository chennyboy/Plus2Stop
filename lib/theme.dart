import 'dart:io';
import 'package:flutter/material.dart';

// The only saturated colors around a photo are the brand and keyboard focus.
const canvasMatte = Color(0xff020203);
const base = Color(0xff0e0e0f);
const panel = Color(0xff202022);
const toolRail = Color(0xff242426);
const raised = Color(0xff343437);
const border = Color(0xff3b3b3e);
const ink = Color(0xfff6f6f6);
const dust = Color(0xffc2c2c5);
const accent = Color(0xfff9b955);
const selectedSurface = Color(0xff3c3932);
const focusRing = Color(0xffa5d4ff);
const fieldEdge = Color(0xff818185);
const text = TextStyle(fontSize: 13, color: ink);
const small = TextStyle(fontSize: 12, color: dust);
const line = BorderSide(color: border);
const gap = SizedBox(width: 8);
const rule = VerticalDivider(
  width: 21,
  indent: 12,
  endIndent: 12,
  color: border,
);

String shortcut(String keys) {
  if (!Platform.isMacOS) return keys;
  return keys
      .replaceAll(RegExp(r'Ctrl\s*\+\s*Y'), '⇧⌘Z')
      .replaceAll(RegExp(r'Ctrl\s*\+\s*Shift\s*\+\s*'), '⇧⌘')
      .replaceAll(RegExp(r'Ctrl\s*\+\s*'), '⌘')
      .replaceAll('Ctrl', 'Command');
}

ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    primary: accent,
    onPrimary: canvasMatte,
    primaryContainer: selectedSurface,
    onPrimaryContainer: ink,
    secondary: accent,
    onSecondary: canvasMatte,
    secondaryContainer: selectedSurface,
    onSecondaryContainer: ink,
    surface: panel,
    onSurface: ink,
    onSurfaceVariant: dust,
    surfaceContainer: panel,
    surfaceContainerHigh: raised,
    surfaceContainerHighest: border,
    surfaceContainerLow: base,
    outline: fieldEdge,
    outlineVariant: border,
    surfaceTint: Colors.transparent,
    error: const Color(0xffff9c98),
  );
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  const label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  const field = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide(color: fieldEdge),
  );
  final keyboardBorder = WidgetStateProperty.resolveWith<BorderSide?>(
    (states) => states.contains(WidgetState.focused)
        ? const BorderSide(color: focusRing, width: 2)
        : null,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: base,
    fontFamily: Platform.isWindows ? 'Segoe UI' : null,
    // Keep stock Material fields and menus aligned with the desktop labels.
    // The platform text scaler remains in control of accessibility sizing.
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 14),
      bodyMedium: TextStyle(fontSize: 13),
      bodySmall: TextStyle(fontSize: 12),
      titleMedium: TextStyle(fontSize: 14),
      titleSmall: TextStyle(fontSize: 13),
      labelLarge: TextStyle(fontSize: 13),
      labelMedium: TextStyle(fontSize: 12),
    ),
    splashFactory: NoSplash.splashFactory,
    dividerColor: border,
    focusColor: focusRing.withValues(alpha: .27),
    hoverColor: Colors.white.withValues(alpha: .055),
    dividerTheme: const DividerThemeData(color: border, thickness: 1),
    iconTheme: const IconThemeData(color: dust, size: 19),
    textSelectionTheme: const TextSelectionThemeData(
      selectionColor: Color(0x66F9B955),
      cursorColor: accent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            shape: buttonShape,
            textStyle: label,
            minimumSize: const Size(76, 40),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: Color(0xff123452), width: 3)
                  : null,
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: buttonShape,
        textStyle: label,
        foregroundColor: ink,
        minimumSize: const Size(48, 40),
      ).copyWith(side: keyboardBorder),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        foregroundColor: ink,
        textStyle: label,
        minimumSize: const Size(76, 40),
      ).copyWith(side: keyboardBorder),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
      contentTextStyle: text.copyWith(height: 1.45, color: dust),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: line,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: base,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      hintStyle: small,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: const BorderSide(color: focusRing, width: 2),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: raised,
      surfaceTintColor: Colors.transparent,
      textStyle: text,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: line,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: raised,
        border: Border.all(color: const Color(0xff484b51)),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
      ),
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
      textStyle: small.copyWith(color: ink),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: raised,
      contentTextStyle: text,
      actionTextColor: accent,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

class DialogHeading extends StatelessWidget {
  const DialogHeading(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: accent),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          label,
          style: text.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}
