import 'package:flutter/material.dart';

/// Core color palette for NEXUS Dark Glassmorphism UI.
class NexusColors {
  NexusColors._();

  // Deep navy & obsidian backgrounds
  static const Color bgDeep = Color(0xFF050814);
  static const Color bgNavy = Color(0xFF0A1024);
  static const Color bgSurface = Color(0xFF111936);
  static const Color bgCard = Color(0x1AFFFFFF);
  static const Color bgCardStrong = Color(0x261B284D);

  // Borders & glass highlights
  static const Color glassBorder = Color(0x2E7CE8FF);
  static const Color glassBorderSubtle = Color(0x1FFFFFFF);
  static const Color glassHighlight = Color(0x33FFFFFF);

  // Accents
  static const Color cyan = Color(0xFF22D3EE);
  static const Color cyanBright = Color(0xFF67E8F9);
  static const Color blue = Color(0xFF3B82F6);
  static const Color indigo = Color(0xFF6366F1);
  static const Color purple = Color(0xFFA855F7);

  // Semantic status
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);
  static const Color orange = Color(0xFFFB923C);

  // Text
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF040711),
      Color(0xFF0B132B),
      Color(0xFF070C1E),
    ],
  );

  static const LinearGradient cyanBlueGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cyan, blue],
  );

  static const LinearGradient auraGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cyan, indigo, purple],
  );
}
