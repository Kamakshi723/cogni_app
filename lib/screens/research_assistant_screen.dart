import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/local_rag_engine.dart';
import '../services/rag_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final List<RagSource> sources;
  final bool isError;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.sources = const [],
    this.isError = false,
  });
}

class ResearchAssistantScreen extends StatefulWidget {
  final String? initialQuery;

  const ResearchAssistantScreen({
    super.key,
    this.initialQuery,
  });

  @override
  State<ResearchAssistantScreen> createState() => _ResearchAssistantScreenState();
}

class _ResearchAssistantScreenState extends State<ResearchAssistantScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];

  bool _isLoading = false;
  bool _isCheckingHealth = false;
  bool? _isBackendOnline;
  bool _hasOnDeviceIndex = false;
  String _currentBaseUrl = '';
  Timer? _reconnectTimer;

  @override
  void initState() {
    super.initState();
    _initBackendStatus();

    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _sendQuery(widget.initialQuery!.trim());
      });
    }
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _startAutoReconnectIfNeeded(bool online) {
    if (online) {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
    } else if (_reconnectTimer == null || !_reconnectTimer!.isActive) {
      _reconnectTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
        if (!mounted || _isBackendOnline == true) {
          _reconnectTimer?.cancel();
          return;
        }
        final ok = await RagService.checkHealth();
        if (!mounted) return;
        if (ok) {
          final updatedBase = await RagService.getBaseUrl();
          if (!mounted) return;
          setState(() {
            _currentBaseUrl = updatedBase;
            _isBackendOnline = true;
            _isCheckingHealth = false;
          });
          _reconnectTimer?.cancel();
        }
      });
    }
  }

  Future<void> _initBackendStatus() async {
    final base = await RagService.getBaseUrl();
    final hasLocal = await LocalRagEngine.ensureLoaded();
    if (!mounted) return;
    setState(() {
      _currentBaseUrl = base;
      _hasOnDeviceIndex = hasLocal;
      _isCheckingHealth = true;
    });

    final online = await RagService.checkHealth();
    final updatedBase = await RagService.getBaseUrl();
    if (!mounted) return;
    setState(() {
      _currentBaseUrl = updatedBase;
      _isBackendOnline = online;
      _isCheckingHealth = false;
    });
    _startAutoReconnectIfNeeded(online);
  }

  Future<void> _checkHealth() async {
    setState(() => _isCheckingHealth = true);
    final online = await RagService.checkHealth();
    final updatedBase = await RagService.getBaseUrl();
    if (!mounted) return;
    setState(() {
      _currentBaseUrl = updatedBase;
      _isBackendOnline = online;
      _isCheckingHealth = false;
    });
    _startAutoReconnectIfNeeded(online);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          online
              ? 'Backend is online and reachable at $_currentBaseUrl'
              : 'Cannot connect to backend at $_currentBaseUrl. Please check if uvicorn is running.',
        ),
        backgroundColor: online ? AppColors.correctGreen : AppColors.errorRed,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendQuery(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty || _isLoading) return;

    _textController.clear();

    // Collect recent non-error turns for multi-turn panel follow-ups
    final history = _messages
        .where((m) => !m.isError)
        .toList()
        .reversed
        .take(6)
        .toList()
        .reversed
        .map((m) => {
              'role': m.isUser ? 'user' : 'assistant',
              'content': m.text,
            })
        .toList();

    setState(() {
      _messages.add(
        ChatMessage(
          text: cleanQuery,
          isUser: true,
          timestamp: DateTime.now(),
        ),
      );
      _isLoading = true;
    });
    _scrollToBottom();

    final response = await RagService.queryResearch(cleanQuery, history: history);

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (response.isSuccess) {
        _isBackendOnline = !response.isOnDeviceFallback;
        _messages.add(
          ChatMessage(
            text: response.answer,
            isUser: false,
            timestamp: DateTime.now(),
            sources: response.sources,
          ),
        );
      } else {
        if (response.isNetworkError) {
          _isBackendOnline = false;
        } else {
          _isBackendOnline = true;
        }
        _messages.add(
          ChatMessage(
            text: response.errorMessage ?? 'An unexpected error occurred.',
            isUser: false,
            timestamp: DateTime.now(),
            isError: true,
          ),
        );
      }
    });
    _startAutoReconnectIfNeeded(_isBackendOnline == true);

    _scrollToBottom();
  }

  void _showConfigureUrlDialog() {
    final controller = TextEditingController(text: _currentBaseUrl);

    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.settings_ethernet_rounded, color: AppColors.lightAccent),
              const SizedBox(width: 8),
              Text(
                'Backend Host URL',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Configure where the Flutter app connects for RAG science queries.\n\n'
                '• Same phone via Hotspot/Wi-Fi: enter the laptop IP shown in start_backend.bat (e.g. http://192.168.1.5:8001)\n'
                '• Android Emulator: use http://10.0.2.2:8001',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: 'API Base URL',
                  hintText: 'http://127.0.0.1:8001',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.link_rounded),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('Wi-Fi LAN (10.96.155.113)'),
                    onPressed: () => controller.text = RagService.defaultLanUrl,
                  ),
                  ActionChip(
                    label: const Text('Localhost (127.0.0.1)'),
                    onPressed: () => controller.text = 'http://127.0.0.1:8001',
                  ),
                  ActionChip(
                    label: const Text('Android Emulator (10.0.2.2)'),
                    onPressed: () => controller.text = 'http://10.0.2.2:8001',
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.lightAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final newUrl = controller.text.trim();
                if (newUrl.isNotEmpty) {
                  await RagService.setBaseUrl(newUrl);
                  if (mounted) {
                    setState(() => _currentBaseUrl = newUrl);
                    _checkHealth();
                  }
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save & Test'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
    final surface = isDark ? AppColors.darkSurface : Colors.white;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cognitive Science Assistant',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isBackendOnline == true
                        ? AppColors.correctGreen
                        : (_isBackendOnline == false
                            ? (_hasOnDeviceIndex ? const Color(0xFF06B6D4) : AppColors.errorRed)
                            : Colors.amber),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _isCheckingHealth
                      ? 'Checking backend...'
                      : (_isBackendOnline == true
                          ? 'Online (RAG Active)'
                          : (_hasOnDeviceIndex
                              ? 'On-Device RAG Active (${LocalRagEngine.corpusCount} Studies)'
                              : 'Backend Offline')),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Check Connection',
            color: textSecondary,
            onPressed: _checkHealth,
          ),
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Configure Backend URL',
            color: textSecondary,
            onPressed: _showConfigureUrlDialog,
          ),
          if (_messages.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Clear Chat',
              color: textSecondary,
              onPressed: () {
                setState(() => _messages.clear());
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Status banner when running in built-in standalone on-device mode
            if (_isBackendOnline == false)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                color: _hasOnDeviceIndex
                    ? const Color(0xFF06B6D4).withValues(alpha: 0.12)
                    : AppColors.errorRed.withValues(alpha: 0.12),
                child: Row(
                  children: [
                    Icon(
                      _hasOnDeviceIndex ? Icons.auto_awesome_rounded : Icons.warning_amber_rounded,
                      size: 18,
                      color: _hasOnDeviceIndex ? const Color(0xFF0891B2) : AppColors.errorRed,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _hasOnDeviceIndex
                            ? 'On-Device Mode: Answering with ${LocalRagEngine.corpusCount} built-in PubMed studies. Connect Wi-Fi server for Gemini.'
                            : 'Backend offline. Use run_chrome.bat / start_backend.bat (retrying...)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: _hasOnDeviceIndex ? const Color(0xFF0E7490) : AppColors.errorRed,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _checkHealth,
                      child: const Text('Retry', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _showConfigureUrlDialog,
                      child: const Text('Settings', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),

            // Main Message list / Empty State
            Expanded(
              child: _messages.isEmpty
                  ? _buildEmptyState(isDark, textPrimary, textSecondary, surface, border)
                  : ListView.builder(
                      controller: _scrollController,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(AppTheme.s16),
                      itemCount: _messages.length + (_isLoading ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _messages.length && _isLoading) {
                          return _buildLoadingBubble(isDark, textSecondary);
                        }
                        return _buildMessageItem(_messages[index], isDark, textPrimary, textSecondary, border);
                      },
                    ),
            ),

            // Input Bar
            _buildInputBar(isDark, surface, border, textPrimary, textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color surface,
    Color border,
  ) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(AppTheme.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          // Hero banner
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4338CA), Color(0xFF6366F1), Color(0xFF312E81)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4338CA).withValues(alpha: 0.3),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.psychology_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PubMed RAG Engine',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            'Evidence-Grounded AI',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Ask questions about cognitive science, response inhibition, working memory capacity, and the mechanisms behind Cogni training protocols. Every response cites peer-reviewed PubMed literature.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Starter question chips section
          Text(
            'EXPLORE COGNITIVE SCIENCE',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 12),

          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: RagService.starterPrompts.map((prompt) {
              return InkWell(
                onTap: () => _sendQuery(prompt),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                    boxShadow: isDark ? null : AppTheme.softShadow,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 14, color: AppColors.lightAccent),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          prompt,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 24),

          // Architecture disclaimer card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurfaceAlt : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.verified_rounded, size: 18, color: AppColors.correctGreen),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Educational Assistant: Cogni synthesizes retrieved research papers. It is intended for educational exploration of cognitive psychology and does not offer medical diagnoses.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textSecondary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(
    ChatMessage message,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color border,
  ) {
    if (message.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(4),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4338CA).withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  message.text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: isDark ? AppColors.darkSurfaceAlt : const Color(0xFFE2E8F0),
              child: const Icon(Icons.person_rounded, size: 18, color: AppColors.lightAccent),
            ),
          ],
        ),
      );
    }

    // Assistant response
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: message.isError
                ? AppColors.errorRed.withValues(alpha: 0.15)
                : AppColors.lightAccent.withValues(alpha: 0.15),
            child: Icon(
              message.isError ? Icons.error_outline_rounded : Icons.psychology_rounded,
              size: 18,
              color: message.isError ? AppColors.errorRed : AppColors.lightAccent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: message.isError
                    ? (isDark
                        ? AppColors.errorRed.withValues(alpha: 0.1)
                        : const Color(0xFFFEF2F2))
                    : (isDark ? AppColors.darkSurface : Colors.white),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
                border: Border.all(
                  color: message.isError ? AppColors.errorRed.withValues(alpha: 0.4) : border,
                ),
                boxShadow: isDark ? null : AppTheme.softShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        message.isError ? 'System Notice' : 'Scientific Explanation',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: message.isError ? AppColors.errorRed : AppColors.lightAccent,
                          letterSpacing: 0.3,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Copy Answer',
                        color: textSecondary,
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: message.text));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Copied response to clipboard'),
                              duration: Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Message text
                  SelectableText(
                    message.text,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: textPrimary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),

                  // Render citations / sources if present
                  if (message.sources.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.menu_book_rounded, size: 14, color: AppColors.lightAccent),
                        const SizedBox(width: 6),
                        Text(
                          'RETRIEVED RESEARCH SOURCES (${message.sources.length})',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Column(
                      children: message.sources.map((source) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.darkSurfaceAlt : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? AppColors.darkBorder : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.lightAccent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '[${source.number}]',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      source.title,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'PMID: ${source.pmid}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: textSecondary,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () {
                                      Clipboard.setData(ClipboardData(text: source.url));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Copied URL: ${source.url}'),
                                          duration: const Duration(seconds: 2),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    },
                                    child: const Row(
                                      children: [
                                        Icon(Icons.link_rounded, size: 13, color: AppColors.lightAccent),
                                        SizedBox(width: 3),
                                        Text(
                                          'Copy Link',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.lightAccent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingBubble(bool isDark, Color textSecondary) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.lightAccent.withValues(alpha: 0.15),
            child: const Icon(Icons.psychology_rounded, size: 18, color: AppColors.lightAccent),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.lightAccent),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Consulting PubMed & Gemini...',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(
    bool isDark,
    Color surface,
    Color border,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surface,
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurfaceAlt : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _textController,
                textInputAction: TextInputAction.send,
                onSubmitted: _sendQuery,
                enabled: !_isLoading,
                style: TextStyle(fontSize: 14, color: textPrimary),
                decoration: InputDecoration(
                  hintText: 'Ask a cognitive science question...',
                  hintStyle: TextStyle(fontSize: 13, color: textSecondary),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  suffixIcon: _textController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _textController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
              ),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 20),
              onPressed: _isLoading || _textController.text.trim().isEmpty
                  ? null
                  : () => _sendQuery(_textController.text),
            ),
          ),
        ],
      ),
    );
  }
}
