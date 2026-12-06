import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/session_model.dart';
import '../services/analytics_service.dart';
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

  Future<void> _loadDemoData() async {
    await StorageService.seedVivaDemoSessions();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Loaded past 7 days demo progress across all 5 games!'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );
  }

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

  /// Aggregates sessions into daily points over the past 7 calendar days (0 = 6 days ago, 6 = Today)
  /// and fits a smooth non-linear quadratic trendline across active days.
  ({
    List<FlSpot> dailySpots,
    List<FlSpot> nonlinearCurveSpots,
    List<DateTime> dayDates,
    String equation,
    double rSquared,
  }) _buildSevenDayProgress(List<SessionModel> sessions) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayDates = List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));

    final buckets = List.generate(7, (_) => <double>[]);
    for (final s in sessions) {
      final d = DateTime(s.createdAt.year, s.createdAt.month, s.createdAt.day);
      final diff = today.difference(d).inDays;
      if (diff >= 0 && diff < 7) {
        final idx = 6 - diff;
        buckets[idx].add(s.score.toDouble());
      }
    }

    final dailySpots = <FlSpot>[];
    final activeScores = <double>[];
    for (int i = 0; i < 7; i++) {
      if (buckets[i].isNotEmpty) {
        final avg = buckets[i].reduce((a, b) => a + b) / buckets[i].length;
        dailySpots.add(FlSpot(i.toDouble(), avg));
        activeScores.add(avg);
      }
    }

    if (dailySpots.length < 3) {
      return (
        dailySpots: dailySpots,
        nonlinearCurveSpots: dailySpots,
        dayDates: dayDates,
        equation: activeScores.isEmpty
            ? 'No sessions in past 7 days'
            : 'Need 3+ active days for curve fit',
        rSquared: 0.0,
      );
    }

    // Fit quadratic curve over active day indices mapped smoothly onto the 0..6 timeline
    final fit = AnalyticsService.fitQuadraticLearningCurve(activeScores);
    final firstX = dailySpots.first.x;
    final lastX = dailySpots.last.x;
    final spanX = max(1.0, lastX - firstX);
    final maxFitX = max(1.0, (activeScores.length - 1).toDouble());

    final mappedCurve = fit.curveSpots
        .map((pt) => FlSpot(firstX + (pt.x / maxFitX) * spanX, pt.y))
        .toList();

    return (
      dailySpots: dailySpots,
      nonlinearCurveSpots: mappedCurve,
      dayDates: dayDates,
      equation: fit.equation,
      rSquared: fit.rSquared,
    );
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

    List<SessionModel> filteredSessions = [];
    int currentLevel = 1;

    switch (_selectedGameIndex) {
      case 1:
        filteredSessions = StorageService.getSessions();
        currentLevel = StorageService.getHighestUnlockedLevel();
        break;
      case 2:
        filteredSessions = StorageService.getMatrixSessions();
        currentLevel = StorageService.getMatrixHighestUnlockedLevel();
        break;
      case 3:
        filteredSessions = StorageService.getSpeedTapSessions();
        currentLevel = StorageService.getSpeedTapHighestUnlockedLevel();
        break;
      case 4:
        filteredSessions = StorageService.getRadarSessions();
        currentLevel = StorageService.getRadarHighestUnlockedLevel();
        break;
      case 5:
        filteredSessions = StorageService.getLogicSessions();
        currentLevel = StorageService.getLogicHighestUnlockedLevel();
        break;
      case 0:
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

    final sevenDay = _buildSevenDayProgress(filteredSessions);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Progress',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _loadDemoData,
              icon: Icon(Icons.auto_graph_rounded, size: 18, color: activeColor),
              label: Text(
                'Demo Data',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: activeColor,
                ),
              ),
            ),
          ),
        ],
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
                const SizedBox(height: 24),
                EmptyState(
                  icon: activeFilter.icon,
                  title: 'No sessions recorded yet',
                  description: _selectedGameIndex == 0
                      ? 'Play a game or load 7-day demo progress to see your non-linear trend.'
                      : 'Complete a level in ${activeFilter.name} to view your 7-day progress curve.',
                  buttonText: 'Play ${activeFilter.shortName}',
                  onAction: () => _navigateToGameIntro(_selectedGameIndex),
                ),
                const SizedBox(height: 12),
                Center(
                  child: OutlinedButton.icon(
                    onPressed: _loadDemoData,
                    icon: const Icon(Icons.auto_graph_rounded, size: 18),
                    label: const Text('Load 7-Day Demo Progress'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: activeColor,
                      side: BorderSide(color: activeColor),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 36),
              ] else ...[
                // ONLY ONE CLEAN GRAPH: Past 7 Days Non-Linear Progress
                CogniCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PAST 7 DAYS PROGRESS',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                    color: textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  sevenDay.dailySpots.length >= 3
                                      ? '${sevenDay.equation}  (R² = ${sevenDay.rSquared.toStringAsFixed(2)})'
                                      : sevenDay.equation,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: activeColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: activeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                            ),
                            child: Text(
                              'NON-LINEAR · ${activeFilter.shortName.toUpperCase()}',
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
                        height: 200,
                        child: sevenDay.dailySpots.isEmpty
                            ? Center(
                                child: Text(
                                  'No sessions in the past 7 days yet.',
                                  style: TextStyle(fontSize: 13, color: textSecondary),
                                ),
                              )
                            : LineChart(
                                LineChartData(
                                  minX: 0,
                                  maxX: 6,
                                  minY: 0,
                                  maxY: 100,
                                  gridData: FlGridData(
                                    show: true,
                                    drawVerticalLine: false,
                                    horizontalInterval: 25,
                                    getDrawingHorizontalLine: (_) => FlLine(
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
                                        getTitlesWidget: (val, _) => Text(
                                          val.toInt().toString(),
                                          style: TextStyle(
                                            color: textSecondary,
                                            fontSize: 11,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        interval: 1,
                                        getTitlesWidget: (val, _) {
                                          final idx = val.toInt();
                                          if (idx < 0 || idx >= 7) return const SizedBox.shrink();
                                          final label = idx == 6
                                              ? 'Today'
                                              : DateFormat('E').format(sevenDay.dayDates[idx]);
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 6),
                                            child: Text(
                                              label,
                                              style: TextStyle(
                                                color: idx == 6 ? activeColor : textSecondary,
                                                fontSize: 10.5,
                                                fontWeight: idx == 6 ? FontWeight.w700 : FontWeight.w500,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  borderData: FlBorderData(show: false),
                                  lineBarsData: [
                                    // Smooth non-linear polynomial trend curve
                                    if (sevenDay.nonlinearCurveSpots.length >= 2)
                                      LineChartBarData(
                                        spots: sevenDay.nonlinearCurveSpots,
                                        isCurved: true,
                                        curveSmoothness: 0.4,
                                        color: activeColor,
                                        barWidth: 3.0,
                                        belowBarData: BarAreaData(
                                          show: true,
                                          color: activeColor.withValues(alpha: 0.14),
                                        ),
                                        dotData: const FlDotData(show: false),
                                      ),
                                    // Daily average points
                                    LineChartBarData(
                                      spots: sevenDay.dailySpots,
                                      isCurved: false,
                                      barWidth: 0,
                                      color: Colors.transparent,
                                      dotData: FlDotData(
                                        show: true,
                                        getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                                          radius: 4.5,
                                          color: activeColor,
                                          strokeWidth: 2,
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
