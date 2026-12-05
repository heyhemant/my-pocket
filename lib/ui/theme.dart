import 'package:flutter/material.dart';
import 'package:temp_wallet/models/wallet_item.dart';

class WalletTheme {
  WalletTheme._();

  static const _seedColor = Color(0xFF0F766E); // Deep Teal

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF6F7F9),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Color(0xFFF6F7F9),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.dark,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0E1116),
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0xFF171C24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Color(0xFF0E1116),
      ),
    );
  }

  static Color categoryColor(WalletCategory category, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (category) {
      WalletCategory.ticket =>
        isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
      WalletCategory.pass =>
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
      WalletCategory.receipt =>
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
      WalletCategory.note =>
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
    };
  }

  static IconData categoryIcon(WalletCategory category) {
    return switch (category) {
      WalletCategory.ticket => Icons.confirmation_number_rounded,
      WalletCategory.pass => Icons.badge_rounded,
      WalletCategory.receipt => Icons.receipt_long_rounded,
      WalletCategory.note => Icons.sticky_note_2_rounded,
    };
  }
}
