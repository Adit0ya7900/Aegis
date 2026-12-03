import 'package:material_ui/material_ui.dart';

class AegisTheme {
  static const Color primaryGreen = Color(0xFF17704B);
  static const Color deepGreen = Color(0xFF0C442E);
  static const Color leafGreen = Color(0xFF34A06F);
  static const Color seafoam = Color(0xFF72BA9B);
  static const Color primaryTeal = primaryGreen;
  static const Color deepTeal = deepGreen;
  static const Color mintTint = Color(0xFFE6F5ED);
  static const Color sosCoral = Color(0xFFD94B34);
  static const Color warmAmber = Color(0xFFE38B3A);
  static const Color safeGreen = Color(0xFF1E844E);
  static const Color surfaceBg = Color(0xFFF3F8F5);
  static const Color inkDark = Color(0xFF10291E);
  static const Color inkMuted = Color(0xFF557063);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF0C442E), Color(0xFF17704B), Color(0xFF2D9669)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sosGradient = LinearGradient(
    colors: [Color(0xFFD94B34), Color(0xFFEC7243)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static ThemeData lightTheme() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryGreen,
      primary: primaryGreen,
      secondary: leafGreen,
      error: sosCoral,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: inkDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: inkDark,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white.withValues(alpha: 0.92),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFFD6EAE0)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.96),
        indicatorColor: mintTint,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? primaryGreen : inkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? primaryGreen : inkMuted,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF9FDFA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFCDE3D7)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFCDE3D7)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: primaryGreen, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryGreen,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          side: const BorderSide(color: Color(0xFFBBDCCB)),
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: primaryGreen,
        thumbColor: primaryGreen,
        inactiveTrackColor: mintTint,
      ),
    );
  }

  static Color urgencyColor(String urgency) {
    switch (urgency) {
      case 'critical':
        return sosCoral;
      case 'high':
        return warmAmber;
      default:
        return primaryGreen;
    }
  }

  static Color categoryColor(String category) {
    switch (category) {
      case 'health':
        return const Color(0xFF17704B);
      case 'food_water':
        return const Color(0xFF1A8774);
      case 'shelter':
        return const Color(0xFF3E7B52);
      case 'rescue':
        return const Color(0xFFD97236);
      case 'supplies':
        return const Color(0xFF2D9669);
      default:
        return primaryGreen;
    }
  }

  static IconData categoryIcon(String category) {
    switch (category) {
      case 'health':
        return Icons.medical_services_rounded;
      case 'food_water':
        return Icons.water_drop_rounded;
      case 'shelter':
        return Icons.night_shelter_rounded;
      case 'rescue':
        return Icons.emergency_rounded;
      case 'supplies':
        return Icons.inventory_2_rounded;
      default:
        return Icons.volunteer_activism_rounded;
    }
  }

  static String categoryLabel(String category) {
    switch (category) {
      case 'health':
        return 'Health / Medical';
      case 'food_water':
        return 'Food & Water';
      case 'shelter':
        return 'Shelter';
      case 'rescue':
        return 'Rescue / Transport';
      case 'supplies':
        return 'Essential Supplies';
      default:
        return 'Other Need';
    }
  }
}
