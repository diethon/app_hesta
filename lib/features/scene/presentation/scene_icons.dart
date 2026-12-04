import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

class SceneAtmosphere {
  const SceneAtmosphere({
    required this.icon,
    required this.accentColor,
    required this.gradient,
    required this.vietnameseLabel,
  });

  final IconData icon;
  final Color accentColor;
  final List<Color> gradient;
  final String vietnameseLabel;
}

abstract final class SceneIcons {
  static const Map<String, IconData> iconMap = {
    'home': LucideIcons500.house,
    'sun': LucideIcons500.sun,
    'morning': LucideIcons500.sun,
    'moon': LucideIcons500.moon,
    'night': LucideIcons500.moon,
    'bed': LucideIcons500.bed,
    'movie': LucideIcons500.clapperboard,
    'tv': LucideIcons500.tv,
    'coffee': LucideIcons500.coffee,
    'music': LucideIcons500.music,
    'book': LucideIcons500.bookOpen,
    'briefcase': LucideIcons500.briefcase,
    'work': LucideIcons500.briefcase,
    'shield': LucideIcons500.shield,
    'security': LucideIcons500.shieldCheck,
    'utensils': LucideIcons500.utensils,
    'zap': LucideIcons500.zap,
    'flame': LucideIcons500.flame,
    'wind': LucideIcons500.wind,
    'sparkles': LucideIcons500.sparkles,
    'bell': LucideIcons500.bell,
    'exit': LucideIcons500.logOut,
    'party': LucideIcons500.partyPopper,
    // Keys the web icon picker saves, so web-made scenes show the same icon here.
    'door': LucideIcons500.doorClosed,
    'film': LucideIcons500.clapperboard,
    'sofa': LucideIcons500.sofa,
    'car': LucideIcons500.car,
    'leaf': LucideIcons500.leaf,
    'plane': LucideIcons500.plane,
    'activity': LucideIcons500.heartPulse,
    'thermometer': LucideIcons500.thermometer,
    'snowflake': LucideIcons500.snowflake,
    'droplet': LucideIcons500.droplet,
    'lock': LucideIcons500.lock,
  };

  static final Map<String, SceneAtmosphere> _atmosphereMap = {
    'home': const SceneAtmosphere(
      icon: LucideIcons500.house,
      accentColor: Color(0xFF38BDF8), // Sky Blue
      gradient: [Color(0xFF0284C7), Color(0xFF0369A1)],
      vietnameseLabel: 'Ở nhà',
    ),
    'sun': const SceneAtmosphere(
      icon: LucideIcons500.sun,
      accentColor: Color(0xFFFBBF24), // Amber Sun
      gradient: [Color(0xFFF59E0B), Color(0xFFD97706)],
      vietnameseLabel: 'Buổi sáng',
    ),
    'morning': const SceneAtmosphere(
      icon: LucideIcons500.sun,
      accentColor: Color(0xFFFBBF24),
      gradient: [Color(0xFFF59E0B), Color(0xFFD97706)],
      vietnameseLabel: 'Buổi sáng',
    ),
    'moon': const SceneAtmosphere(
      icon: LucideIcons500.moon,
      accentColor: Color(0xFF818CF8), // Indigo
      gradient: [Color(0xFF6366F1), Color(0xFF4338CA)],
      vietnameseLabel: 'Buổi tối',
    ),
    'night': const SceneAtmosphere(
      icon: LucideIcons500.moon,
      accentColor: Color(0xFF818CF8),
      gradient: [Color(0xFF6366F1), Color(0xFF4338CA)],
      vietnameseLabel: 'Buổi tối',
    ),
    'bed': const SceneAtmosphere(
      icon: LucideIcons500.bed,
      accentColor: Color(0xFFA78BFA), // Lavender
      gradient: [Color(0xFF7C3AED), Color(0xFF5B21B6)],
      vietnameseLabel: 'Giấc ngủ',
    ),
    'movie': const SceneAtmosphere(
      icon: LucideIcons500.clapperboard,
      accentColor: Color(0xFFF472B6), // Neon Pink/Rose
      gradient: [Color(0xFFE11D48), Color(0xFF9F1239)],
      vietnameseLabel: 'Xem phim',
    ),
    'tv': const SceneAtmosphere(
      icon: LucideIcons500.tv,
      accentColor: Color(0xFFC084FC),
      gradient: [Color(0xFF9333EA), Color(0xFF6B21A8)],
      vietnameseLabel: 'Giải trí',
    ),
    'coffee': const SceneAtmosphere(
      icon: LucideIcons500.coffee,
      accentColor: Color(0xFFFB923C), // Warm Coffee
      gradient: [Color(0xFFEA580C), Color(0xFFC2410C)],
      vietnameseLabel: 'Cà phê',
    ),
    'music': const SceneAtmosphere(
      icon: LucideIcons500.music,
      accentColor: Color(0xFF34D399), // Mint Green
      gradient: [Color(0xFF10B981), Color(0xFF047857)],
      vietnameseLabel: 'Âm nhạc',
    ),
    'book': const SceneAtmosphere(
      icon: LucideIcons500.bookOpen,
      accentColor: Color(0xFF2DD4BF), // Teal
      gradient: [Color(0xFF0D9488), Color(0xFF0F766E)],
      vietnameseLabel: 'Đọc sách',
    ),
    'work': const SceneAtmosphere(
      icon: LucideIcons500.briefcase,
      accentColor: Color(0xFF60A5FA), // Azure
      gradient: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
      vietnameseLabel: 'Làm việc',
    ),
    'briefcase': const SceneAtmosphere(
      icon: LucideIcons500.briefcase,
      accentColor: Color(0xFF60A5FA),
      gradient: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
      vietnameseLabel: 'Công việc',
    ),
    'shield': const SceneAtmosphere(
      icon: LucideIcons500.shield,
      accentColor: Color(0xFF10B981), // Emerald
      gradient: [Color(0xFF059669), Color(0xFF047857)],
      vietnameseLabel: 'An ninh',
    ),
    'security': const SceneAtmosphere(
      icon: LucideIcons500.shieldCheck,
      accentColor: Color(0xFF10B981),
      gradient: [Color(0xFF059669), Color(0xFF047857)],
      vietnameseLabel: 'Bảo vệ',
    ),
    'utensils': const SceneAtmosphere(
      icon: LucideIcons500.utensils,
      accentColor: Color(0xFFF97316),
      gradient: [Color(0xFFEA580C), Color(0xFF9A3412)],
      vietnameseLabel: 'Ăn uống',
    ),
    'zap': const SceneAtmosphere(
      icon: LucideIcons500.zap,
      accentColor: Color(0xFFFBBF24),
      gradient: [Color(0xFFEAB308), Color(0xFFA16207)],
      vietnameseLabel: 'Tiết kiệm điện',
    ),
    'party': const SceneAtmosphere(
      icon: LucideIcons500.partyPopper,
      accentColor: Color(0xFFE879F9), // Fuchsia
      gradient: [Color(0xFFC026D3), Color(0xFF86198F)],
      vietnameseLabel: 'Tiệc tùng',
    ),
    'exit': const SceneAtmosphere(
      icon: LucideIcons500.logOut,
      accentColor: Color(0xFF94A3B8), // Slate
      gradient: [Color(0xFF475569), Color(0xFF334155)],
      vietnameseLabel: 'Rời nhà',
    ),
    'sparkles': const SceneAtmosphere(
      icon: LucideIcons500.sparkles,
      accentColor: Color(0xFFA855F7), // Purple Sparkle
      gradient: [Color(0xFF9333EA), Color(0xFF6B21A8)],
      vietnameseLabel: 'Kỳ diệu',
    ),
  };

  static IconData getIcon(String? iconName) {
    if (iconName == null || iconName.isEmpty) {
      return LucideIcons500.sparkles;
    }
    return iconMap[iconName.toLowerCase()] ?? LucideIcons500.sparkles;
  }

  static SceneAtmosphere getAtmosphere(String? iconName) {
    final key = (iconName ?? '').toLowerCase().trim();
    return _atmosphereMap[key] ??
        SceneAtmosphere(
          icon: getIcon(iconName),
          accentColor: const Color(0xFF4C9EFF),
          gradient: const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
          vietnameseLabel: 'Kịch bản',
        );
  }
}
