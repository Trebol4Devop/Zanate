import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:comunidad_universitaria/core/config/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AppTheme system UI overlay styles', () {
    test('lightTheme configura barra de navegación clara con iconos oscuros', () {
      const style = AppTheme.lightSystemUiOverlayStyle;

      expect(style.systemNavigationBarColor, Colors.white);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(AppTheme.systemUiOverlayStyleFor(false), style);
      expect(AppTheme.lightTheme.appBarTheme.systemOverlayStyle, style);
    });

    test('darkTheme configura barra de navegación oscura con iconos claros', () {
      const style = AppTheme.darkSystemUiOverlayStyle;

      expect(style.systemNavigationBarColor, AppTheme.darkCard);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(AppTheme.systemUiOverlayStyleFor(true), style);
      expect(AppTheme.darkTheme.appBarTheme.systemOverlayStyle, style);
    });
  });
}
