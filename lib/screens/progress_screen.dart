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
  List<MlModelBenchmark> _benchmarks = const [];

  @override
  void initState() {
    super.initState();
    _loadBenchmarks();
  }

  Future<void> _loadBenchmarks() async {
    final rows = await AnalyticsService.fetchModelBenchmarks();
    if (!mounted) return;
    setState(() => _benchmarks = rows);
  }

  Future<void> _loadDemoData() async {
    await StorageService.seedVivaDemoSessions();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Loaded 38 progressive sessions across 5 games with non-linear curves!'),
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final surfaceAlt = isDark ? AppColors.darkSurfaceAlt : AppColors.lightSurfaceAlt;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    final activeFilter = _filters[_selectedGameIndex];
    final activeColor = activeFilter.color;

    final stroopSessions = StorageService.getSessions();
    final matrixSessions = StorageService.getMatrixSessions();
    final speedSessions = StorageService.getSpeedTapSessions();
    final radarSessions = StorageService.getRadarSessions();
    final logicSessions = StorageService.getLogicSessions();

    List<SessionModel> filteredSessions = [];
    int currentLevel = 1;

    switch (_selectedGameIndex) {
      case 1:
        filteredSessions = stroopSessions;
        currentLevel = StorageService.getHighestUnlockedLevel();
        break;
      case 2:
        filteredSessions = matrixSessions;
        currentLevel = StorageService.getMatrixHighestUnlockedLevel();
        break;
      case 3:
        filteredSessions = speedSessions;
        currentLevel = StorageService.getSpeedTapHighestUnlockedLevel();
        break;
      case 4:
        filteredSessions = radarSessions;
        currentLevel = StorageService.getRadarHighestUnlockedLevel();
        break;
      case 5:
        filteredSessions = logicSessions;
        currentLevel = StorageService.getLogicHighestUnlockedLevel();
        break;
      case 0:
      default:
        final all = <SessionModel>[
          ...stroopSessions,
          ...matrixSessions,
          ...speedSessions,
          ...radarSessions,
          ...logicSessions,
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

    // Chronological order (oldest -> newest) for mathematical curve fitting
    final chronological = filteredSessions.reversed.toList();
    final rawScoreSpots = <FlSpot>[];
    final rawRtSpots = <FlSpot>[];
    final scoreVals = <double>[];
    final rtVals = <double>[];

    for (int i = 0; i < chronological.length; i++) {
      final s = chronological[i];
      rawScoreSpots.add(FlSpot(i.toDouble(), s.score.toDouble()));
      rawRtSpots.add(FlSpot(i.toDouble(), s.medianRT.toDouble()));
      scoreVals.add(s.score.toDouble());
      rtVals.add(s.medianRT.toDouble());
    }

    final scoreCurve = AnalyticsService.fitQuadraticLearningCurve(scoreVals);
    final rtDecayCurve = AnalyticsService.fitExponentialRtDecay(rtVals);
    final speedAccEnvelope = AnalyticsService.computeSpeedAccuracyEnvelope(chronological);
    final domainScores = AnalyticsService.computeDomainRadarScores(
      stroop: stroopSessions,
      matrix: matrixSessions,
      speedTap: speedSessions,
      radar: radarSessions,
      logic: logicSessions,
    );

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
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _loadDemoData,
              icon: Icon(Icons.auto_graph_rounded, size: 18, color: activeColor),
              label: Text(
                'Demo Curves',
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
                      ? 'Play a game or tap "Load Demo Analytics" below to inspect non-linear cognitive learning curves.'
                      : 'Complete a level in ${activeFilter.name} or load sample curves to view charts.',
                  buttonText: 'Play ${activeFilter.shortName}',
                  onAction: () => _navigateToGameIntro(_selectedGameIndex),
                ),
                const SizedBox(height: 12),
                Center(
                  child: OutlinedButton.icon(
                    onPressed: _loadDemoData,
                    icon: const Icon(Icons.auto_graph_rounded, size: 18),
                    label: const Text('Load Demo Non-Linear Analytics'),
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
                // 3 Stat Tiles at Top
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

                const SizedBox(height: AppTheme.s16),

                // GRAPH 1: Non-Linear Quadratic Score Learning & Forecast Curve
                _buildNonLinearLearningCard(
                  rawSpots: rawScoreSpots,
                  fit: scoreCurve,
                  activeColor: activeColor,
                  activeFilterName: activeFilter.name,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  border: border,
                ),

                const SizedBox(height: AppTheme.s16),

                // GRAPH 2: Non-Linear Exponential Reaction Time Decay Curve
                _buildRtDecayCard(
                  rawRtSpots: rawRtSpots,
                  fit: rtDecayCurve,
                  rtValues: rtVals,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  border: border,
                ),

                const SizedBox(height: AppTheme.s16),

                // GRAPH 3: Non-Linear Speed-Accuracy Pareto & Yerkes-Dodson Curve
                _buildSpeedAccuracyCard(
                  envelope: speedAccEnvelope,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  border: border,
                ),

                const SizedBox(height: AppTheme.s16),

                // GRAPH 4: 5-Domain Neurocognitive Radar Chart
                _buildDomainRadarCard(
                  domainScores: domainScores,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  border: border,
                ),

                const SizedBox(height: AppTheme.s16),

                // ML Benchmarks Card
                if (_benchmarks.isNotEmpty) ...[
                  _buildMlBenchmarksCard(
                    benchmarks: _benchmarks,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    border: border,
                  ),
                  const SizedBox(height: AppTheme.s20),
                ],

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

  Widget _buildNonLinearLearningCard({
    required List<FlSpot> rawSpots,
    required NonLinearFitResult fit,
    required Color activeColor,
    required String activeFilterName,
    required Color textPrimary,
    required Color textSecondary,
    required Color border,
  }) {
    final maxX = max(1.0, (rawSpots.length - 1).toDouble() + (fit.forecastSpots.isNotEmpty ? 2.0 : 0.0));
    return CogniCard(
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
                      'NON-LINEAR LEARNING & FORECAST CURVE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${fit.equation}   (R² = ${fit.rSquared.toStringAsFixed(2)})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: activeColor,
                      ),
                    ),
                  ],
                ),
              ),
              _pillBadge(activeFilterName.toUpperCase(), activeColor),
            ],
          ),
          const SizedBox(height: AppTheme.s16),
          SizedBox(
            height: 190,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: maxX,
                minY: 0,
                maxY: 100,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: border.withValues(alpha: 0.65),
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
                        style: TextStyle(color: textSecondary, fontSize: 11),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: max(1, (maxX / 5).floor()).toDouble(),
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx > maxX.toInt()) return const SizedBox.shrink();
                        final label = idx >= rawSpots.length ? '+${idx - rawSpots.length + 1}' : '#${idx + 1}';
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: idx >= rawSpots.length ? activeColor : textSecondary,
                              fontSize: 10,
                              fontWeight: idx >= rawSpots.length ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  // Actual raw points (soft dots)
                  LineChartBarData(
                    spots: rawSpots,
                    isCurved: false,
                    color: activeColor.withValues(alpha: 0.32),
                    barWidth: 1.5,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                        radius: 3.2,
                        color: activeColor.withValues(alpha: 0.75),
                        strokeWidth: 1,
                        strokeColor: Colors.white,
                      ),
                    ),
                  ),
                  // Non-linear smooth quadratic curve
                  if (fit.curveSpots.isNotEmpty)
                    LineChartBarData(
                      spots: fit.curveSpots,
                      isCurved: true,
                      curveSmoothness: 0.35,
                      color: activeColor,
                      barWidth: 3.0,
                      belowBarData: BarAreaData(
                        show: true,
                        color: activeColor.withValues(alpha: 0.12),
                      ),
                      dotData: const FlDotData(show: false),
                    ),
                  // Dashed 2-session predictive trajectory
                  if (fit.forecastSpots.length >= 2)
                    LineChartBarData(
                      spots: fit.forecastSpots,
                      isCurved: true,
                      color: const Color(0xFF10B981),
                      barWidth: 2.5,
                      dashArray: [6, 4],
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                          radius: 3.0,
                          color: const Color(0xFF10B981),
                          strokeWidth: 1.2,
                          strokeColor: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _legendDot(activeColor, 'Polynomial Fit'),
              const SizedBox(width: 14),
              _legendDot(activeColor.withValues(alpha: 0.55), 'Raw Sessions'),
              const SizedBox(width: 14),
              _legendDot(const Color(0xFF10B981), 'Dashed Forecast'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRtDecayCard({
    required List<FlSpot> rawRtSpots,
    required NonLinearFitResult fit,
    required List<double> rtValues,
    required Color textPrimary,
    required Color textSecondary,
    required Color border,
  }) {
    const curveColor = Color(0xFF06B6D4);
    final minRt = rtValues.isNotEmpty ? (rtValues.reduce(min) - 80).clamp(150.0, 1500.0) : 200.0;
    final maxRt = rtValues.isNotEmpty ? (rtValues.reduce(max) + 80).clamp(400.0, 2200.0) : 1000.0;
    final gainMs = rtValues.length >= 2 ? (rtValues.first - rtValues.last).round() : 0;

    return CogniCard(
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
                      'EXPONENTIAL RT DECAY (POWER-LAW)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${fit.equation}   (R² = ${fit.rSquared.toStringAsFixed(2)})',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: curveColor,
                      ),
                    ),
                  ],
                ),
              ),
              _pillBadge(
                gainMs >= 0 ? '-${gainMs}ms faster' : '+${gainMs.abs()}ms',
                gainMs >= 0 ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s16),
          SizedBox(
            height: 175,
            child: LineChart(
              LineChartData(
                minY: minRt,
                maxY: maxRt,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: border.withValues(alpha: 0.65),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      getTitlesWidget: (val, _) => Text(
                        '${val.toInt()}ms',
                        style: TextStyle(color: textSecondary, fontSize: 10),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: max(1, (rawRtSpots.length / 5).floor()).toDouble(),
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= rawRtSpots.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '#${idx + 1}',
                            style: TextStyle(color: textSecondary, fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: rawRtSpots,
                    isCurved: false,
                    color: curveColor.withValues(alpha: 0.30),
                    barWidth: 1.5,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                        radius: 3.0,
                        color: curveColor.withValues(alpha: 0.8),
                        strokeWidth: 1,
                        strokeColor: Colors.white,
                      ),
                    ),
                  ),
                  if (fit.curveSpots.isNotEmpty)
                    LineChartBarData(
                      spots: fit.curveSpots,
                      isCurved: true,
                      curveSmoothness: 0.35,
                      color: curveColor,
                      barWidth: 3.0,
                      belowBarData: BarAreaData(
                        show: true,
                        color: curveColor.withValues(alpha: 0.12),
                      ),
                      dotData: const FlDotData(show: false),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedAccuracyCard({
    required SpeedAccuracyEnvelope envelope,
    required Color textPrimary,
    required Color textSecondary,
    required Color border,
  }) {
    const tradeColor = Color(0xFFF59E0B);
    final flowPct = (envelope.flowRatio * 100).round();

    return CogniCard(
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
                      'NON-LINEAR SPEED-ACCURACY TRADEOFF',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Yerkes-Dodson Sigmoidal Envelope (RT ms vs Accuracy %)',
                      style: TextStyle(
                        fontSize: 11,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              _pillBadge('$flowPct% Flow Zone', const Color(0xFF10B981)),
            ],
          ),
          const SizedBox(height: AppTheme.s16),
          SizedBox(
            height: 175,
            child: LineChart(
              LineChartData(
                minX: envelope.minX,
                maxX: envelope.maxX,
                minY: 30,
                maxY: 102,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  horizontalInterval: 20,
                  getDrawingHorizontalLine: (_) => FlLine(color: border.withValues(alpha: 0.55), strokeWidth: 1),
                  getDrawingVerticalLine: (_) => FlLine(color: border.withValues(alpha: 0.35), strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 20,
                      reservedSize: 36,
                      getTitlesWidget: (val, _) => Text(
                        '${val.toInt()}%',
                        style: TextStyle(color: textSecondary, fontSize: 10),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: max(80.0, ((envelope.maxX - envelope.minX) / 4).roundToDouble()),
                      getTitlesWidget: (val, _) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${val.toInt()}ms',
                          style: TextStyle(color: textSecondary, fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  // Smooth non-linear sigmoidal frontier curve
                  if (envelope.curveSpots.isNotEmpty)
                    LineChartBarData(
                      spots: envelope.curveSpots,
                      isCurved: true,
                      curveSmoothness: 0.35,
                      color: tradeColor,
                      barWidth: 2.8,
                      belowBarData: BarAreaData(
                        show: true,
                        color: tradeColor.withValues(alpha: 0.10),
                      ),
                      dotData: const FlDotData(show: false),
                    ),
                  // Observed session scatter points
                  if (envelope.scatterSpots.isNotEmpty)
                    LineChartBarData(
                      spots: envelope.scatterSpots,
                      show: true,
                      barWidth: 0,
                      color: Colors.transparent,
                        dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, _, _, _) {
                          final inFlow = spot.x >= 300 && spot.x <= 750 && spot.y >= 80;
                          return FlDotCirclePainter(
                            radius: 4.2,
                            color: inFlow ? const Color(0xFF10B981) : const Color(0xFF6366F1),
                            strokeWidth: 1.4,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDomainRadarCard({
    required List<double> domainScores,
    required Color textPrimary,
    required Color textSecondary,
    required Color border,
  }) {
    const radarColor = Color(0xFF8B5CF6);
    const labels = [
      'Stroop\nInhibition',
      'Memory\nMatrix',
      'Speed\nTap',
      'Focus\nRadar',
      'Logic\nFlow',
    ];

    return CogniCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '5-DOMAIN COGNITIVE RADAR',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: textSecondary,
                ),
              ),
              _pillBadge('MULTI-DOMAIN', radarColor),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: RadarChart(
              RadarChartData(
                radarShape: RadarShape.polygon,
                tickCount: 4,
                ticksTextStyle: TextStyle(color: textSecondary.withValues(alpha: 0.7), fontSize: 9),
                tickBorderData: BorderSide(color: border.withValues(alpha: 0.7), width: 1),
                gridBorderData: BorderSide(color: border.withValues(alpha: 0.8), width: 1),
                radarBorderData: BorderSide(color: radarColor.withValues(alpha: 0.4), width: 1.5),
                titlePositionPercentageOffset: 0.18,
                titleTextStyle: TextStyle(
                  color: textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                getTitle: (index, angle) => RadarChartTitle(text: labels[index]),
                dataSets: [
                  RadarDataSet(
                    fillColor: radarColor.withValues(alpha: 0.22),
                    borderColor: radarColor,
                    borderWidth: 2.2,
                    entryRadius: 3.5,
                    dataEntries: domainScores
                        .map((score) => RadarEntry(value: score))
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMlBenchmarksCard({
    required List<MlModelBenchmark> benchmarks,
    required Color textPrimary,
    required Color textSecondary,
    required Color border,
  }) {
    return CogniCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ML ADAPTIVE ENGINE (5-FOLD CV)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: textSecondary,
                ),
              ),
              _pillBadge('STACKING', const Color(0xFF6366F1)),
            ],
          ),
          const SizedBox(height: 12),
          ...benchmarks.map((b) {
            final isTop = b.modelName.contains('Stacking');
            final barColor = isTop
                ? const Color(0xFF6366F1)
                : (b.isNonlinear ? const Color(0xFF06B6D4) : textSecondary);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          b.modelName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isTop ? FontWeight.w700 : FontWeight.w500,
                            color: textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        'CV ${b.cvMean.toStringAsFixed(1)}% · AUC ${b.rocAuc.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: barColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (b.cvMean / 100.0).clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: border.withValues(alpha: 0.4),
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _pillBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
        ),
      ],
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
