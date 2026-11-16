import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/session_model.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/cogni_card.dart';
import '../widgets/empty_state.dart';
import 'game_intro_screen.dart';
import 'matrix_intro_screen.dart';
import 'speed_tap_intro_screen.dart';
import 'radar_intro_screen.dart';
import 'logic_intro_screen.dart';
import 'session_detail_screen.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  // 0: All, 1: Stroop, 2: Matrix, 3: Speed, 4: Radar, 5: Logic
  int _selectedGameIndex = 0;

  final List<_GameFilterMeta> _filters = const [
    _GameFilterMeta(
      name: 'All Games',
      shortName: 'All',
      icon: Icons.all_inclusive_rounded,
      color: Color(0xFF6366F1),
    ),
    _GameFilterMeta(
      name: 'Colour Stroop',
      shortName: 'Stroop',
      icon: Icons.palette_rounded,
      color: Color(0xFF6366F1),
    ),
    _GameFilterMeta(
      name: 'Memory Matrix',
      shortName: 'Matrix',
      icon: Icons.grid_view_rounded,
      color: Color(0xFF06B6D4),
    ),
    _GameFilterMeta(
      name: 'Speed Tap',
      shortName: 'Speed',
      icon: Icons.electric_bolt_rounded,
      color: Color(0xFFF59E0B),
    ),
    _GameFilterMeta(
      name: 'Focus Radar',
      shortName: 'Radar',
      icon: Icons.radar_rounded,
      color: Color(0xFF10B981),
    ),
    _GameFilterMeta(
      name: 'Logic Flow',
      shortName: 'Logic',
      icon: Icons.psychology_rounded,
      color: Color(0xFF8B5CF6),
    ),
  ];

  String _formatSessionDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final sessionDay = DateTime(dt.year, dt.month, dt.day);

    final timeStr = DateFormat('h:mm a').format(dt).toLowerCase();

    if (sessionDay == today) {
      return 'Today · $timeStr';
    } else if (sessionDay == yesterday) {
      return 'Yesterday · $timeStr';
    } else {
      final daysAgo = today.difference(sessionDay).inDays;
      if (daysAgo < 7) {
        return '$daysAgo days ago · $timeStr';
      }
      return '${DateFormat('MMM d').format(dt)} · $timeStr';
    }
  }

  Color _getGameColor(String gameName) {
    switch (gameName) {
      case 'Memory Matrix':
        return const Color(0xFF06B6D4);
      case 'Speed Tap':
        return const Color(0xFFF59E0B);
      case 'Focus Radar':
        return const Color(0xFF10B981);
      case 'Logic Flow':
        return const Color(0xFF8B5CF6);
      case 'Colour Stroop':
      default:
        return const Color(0xFF6366F1);
    }
  }

  IconData _getGameIcon(String gameName) {
    switch (gameName) {
      case 'Memory Matrix':
        return Icons.grid_view_rounded;
      case 'Speed Tap':
        return Icons.electric_bolt_rounded;
      case 'Focus Radar':
        return Icons.radar_rounded;
      case 'Logic Flow':
        return Icons.psychology_rounded;
      case 'Colour Stroop':
      default:
        return Icons.palette_rounded;
    }
  }

  void _navigateToGameIntro(int filterIndex) {
    switch (filterIndex) {
      case 2:
        final lvl = StorageService.getMatrixHighestUnlockedLevel();
        Navigator.push(context, MaterialPageRoute(builder: (_) => MatrixIntroScreen(level: lvl)))
            .then((_) => setState(() {}));
        break;
      case 3:
        final lvl = StorageService.getSpeedTapHighestUnlockedLevel();
        Navigator.push(context, MaterialPageRoute(builder: (_) => SpeedTapIntroScreen(level: lvl)))
            .then((_) => setState(() {}));
        break;
      case 4:
        final lvl = StorageService.getRadarHighestUnlockedLevel();
        Navigator.push(context, MaterialPageRoute(builder: (_) => RadarIntroScreen(level: lvl)))
            .then((_) => setState(() {}));
        break;
      case 5:
        final lvl = StorageService.getLogicHighestUnlockedLevel();
        Navigator.push(context, MaterialPageRoute(builder: (_) => LogicIntroScreen(level: lvl)))
            .then((_) => setState(() {}));
        break;
      case 1:
      case 0:
      default:
        final lvl = StorageService.getHighestUnlockedLevel();
        Navigator.push(context, MaterialPageRoute(builder: (_) => GameIntroScreen(level: lvl)))
            .then((_) => setState(() {}));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final surfaceAlt = isDark ? AppColors.darkSurfaceAlt : AppColors.lightSurfaceAlt;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    final activeFilter = _filters[_selectedGameIndex];
    final activeColor = activeFilter.color;

    // Gather sessions according to filter
    List<SessionModel> filteredSessions = [];
    int currentLevel = 1;

    switch (_selectedGameIndex) {
      case 1: // Stroop
        filteredSessions = StorageService.getSessions();
        currentLevel = StorageService.getHighestUnlockedLevel();
        break;
      case 2: // Matrix
        filteredSessions = StorageService.getMatrixSessions();
        currentLevel = StorageService.getMatrixHighestUnlockedLevel();
        break;
      case 3: // Speed Tap
        filteredSessions = StorageService.getSpeedTapSessions();
        currentLevel = StorageService.getSpeedTapHighestUnlockedLevel();
        break;
      case 4: // Focus Radar
        filteredSessions = StorageService.getRadarSessions();
        currentLevel = StorageService.getRadarHighestUnlockedLevel();
        break;
      case 5: // Logic Flow
        filteredSessions = StorageService.getLogicSessions();
        currentLevel = StorageService.getLogicHighestUnlockedLevel();
        break;
      case 0: // All Games
      default:
        final all = <SessionModel>[
          ...StorageService.getSessions(),
          ...StorageService.getMatrixSessions(),
          ...StorageService.getSpeedTapSessions(),
          ...StorageService.getRadarSessions(),
          ...StorageService.getLogicSessions(),
        ];
        all.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        filteredSessions = all;
        currentLevel = [
          StorageService.getHighestUnlockedLevel(),
          StorageService.getMatrixHighestUnlockedLevel(),
          StorageService.getSpeedTapHighestUnlockedLevel(),
          StorageService.getRadarHighestUnlockedLevel(),
          StorageService.getLogicHighestUnlockedLevel(),
        ].reduce(max);
        break;
    }

    final totalBlocks = filteredSessions.length;
    final bestScore = filteredSessions.isNotEmpty
        ? filteredSessions.map((s) => s.score).reduce(max)
        : 0;

    // Chart spots: chronological (oldest to newest)
    final chronological = filteredSessions.reversed.toList();
    final spots = <FlSpot>[];
    for (int i = 0; i < chronological.length; i++) {
      spots.add(FlSpot(i.toDouble(), chronological[i].score.toDouble()));
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Progress & Analytics',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.s20, vertical: AppTheme.s8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Game Filter Tabs Bar
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: List.generate(_filters.length, (idx) {
                    final filter = _filters[idx];
                    final isSelected = _selectedGameIndex == idx;

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedGameIndex = idx),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? filter.color : surfaceAlt,
                            borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                            border: Border.all(
                              color: isSelected ? filter.color : border,
                              width: 1.0,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: filter.color.withValues(alpha: 0.35),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                filter.icon,
                                size: 14,
                                color: isSelected ? Colors.white : textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                filter.shortName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected ? Colors.white : textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),

              const SizedBox(height: AppTheme.s16),

              if (filteredSessions.isEmpty) ...[
                const SizedBox(height: 32),
                EmptyState(
                  icon: activeFilter.icon,
                  title: 'No sessions recorded yet',
                  description: _selectedGameIndex == 0
                      ? 'Play your first cognitive training game to start your analytics.'
                      : 'Complete a level in ${activeFilter.name} to see your performance charts.',
                  buttonText: 'Play ${activeFilter.shortName}',
                  onAction: () => _navigateToGameIntro(_selectedGameIndex),
                ),
                const SizedBox(height: 48),
              ] else ...[
                // Score Over Time Card
                CogniCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'SCORE OVER TIME',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: textSecondary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: activeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                            ),
                            child: Text(
                              activeFilter.name.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: activeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.s20),
                      SizedBox(
                        height: 180,
                        child: LineChart(
                          LineChartData(
                            minY: 0,
                            maxY: 100,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              horizontalInterval: 25,
                              getDrawingHorizontalLine: (value) => FlLine(
                                color: border.withValues(alpha: 0.7),
                                strokeWidth: 1,
                              ),
                            ),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  interval: 25,
                                  reservedSize: 32,
                                  getTitlesWidget: (val, meta) {
                                    return Text(
                                      val.toInt().toString(),
                                      style: TextStyle(
                                        color: textSecondary,
                                        fontSize: 11,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    );
                                  },
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  interval: max(1, (spots.length / 5).floor()).toDouble(),
                                  getTitlesWidget: (val, meta) {
                                    final idx = val.toInt();
                                    if (idx < 0 || idx >= spots.length) return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        '#${idx + 1}',
                                        style: TextStyle(
                                          color: textSecondary,
                                          fontSize: 11,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: spots,
                                isCurved: true,
                                curveSmoothness: 0.2,
                                color: activeColor,
                                barWidth: 2.5,
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: activeColor.withValues(alpha: 0.12),
                                ),
                                dotData: FlDotData(
                                  show: true,
                                  getDotPainter: (spot, percent, barData, index) =>
                                      FlDotCirclePainter(
                                    radius: 3.5,
                                    color: activeColor,
                                    strokeWidth: 1.5,
                                    strokeColor: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppTheme.s16),

                // 3 Stat Tiles
                Row(
                  children: [
                    Expanded(
                      child: _buildSmallStatCard(
                        _selectedGameIndex == 0 ? 'Max Level' : 'Level',
                        'Lv $currentLevel',
                        activeColor,
                        textPrimary,
                        textSecondary,
                        isDark,
                      ),
                    ),
                    const SizedBox(width: AppTheme.s8),
                    Expanded(
                      child: _buildSmallStatCard(
                        'Sessions',
                        '$totalBlocks',
                        const Color(0xFF10B981),
                        textPrimary,
                        textSecondary,
                        isDark,
                      ),
                    ),
                    const SizedBox(width: AppTheme.s8),
                    Expanded(
                      child: _buildSmallStatCard(
                        'Best Score',
                        '$bestScore',
                        const Color(0xFFF59E0B),
                        textPrimary,
                        textSecondary,
                        isDark,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppTheme.s24),

                // Recent Sessions Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'RECENT SESSIONS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: textSecondary,
                      ),
                    ),
                    Text(
                      '$totalBlocks recorded',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.s12),

                // Recent Sessions List
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredSessions.length,
                  separatorBuilder: (ctx, i) => const SizedBox(height: AppTheme.s8),
                  itemBuilder: (ctx, index) {
                    final s = filteredSessions[index];
                    final gameColor = _getGameColor(s.gameName);
                    final gameIcon = _getGameIcon(s.gameName);
                    final levelStr = s.levelBefore == s.levelAfter
                        ? 'Lv ${s.levelAfter}'
                        : 'Lv ${s.levelBefore} → ${s.levelAfter}';

                    return CogniCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SessionDetailScreen(session: s),
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          // Game Badge Icon
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: gameColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(gameIcon, color: gameColor, size: 20),
                          ),
                          const SizedBox(width: 12),

                          // Session Info
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      s.gameName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                                        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                                      ),
                                      child: Text(
                                        levelStr,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _formatSessionDate(s.createdAt),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Score Dial / Pill
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${s.score}',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: s.score >= 60 ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                '${s.accuracy}% acc · ${s.medianRT}ms',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: textSecondary,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary.withValues(alpha: 0.6),
                            size: 18,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppTheme.s24),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmallStatCard(
    String label,
    String value,
    Color accentColor,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    return CogniCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _GameFilterMeta {
  final String name;
  final String shortName;
  final IconData icon;
  final Color color;

  const _GameFilterMeta({
    required this.name,
    required this.shortName,
    required this.icon,
    required this.color,
  });
}
