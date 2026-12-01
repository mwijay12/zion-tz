import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/church_theme_service.dart';
import '../../../core/constants/core_links.dart';
import '../../../core/utils/haptics.dart';
import '../models/copilot_action.dart';
import 'local_faith_ai_engine.dart';

class SayuniCopilotService extends ChangeNotifier {
  static final SayuniCopilotService _instance = SayuniCopilotService._internal();
  factory SayuniCopilotService() => _instance;
  SayuniCopilotService._internal();

  static String get _apiEndpoint => CoreLinks.copilotEndpoint;
  static const String _storageKey = 'sayuni_copilot_chat_history_v1';
  static const String _ordersKey = 'sayuni_member_book_orders_v1';

  final List<CopilotMessage> _messages = [];
  bool _isLoading = false;
  bool _isInitialized = false;

  List<CopilotMessage> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    await _loadSavedHistory();

    // If chat is empty, insert welcoming greeting
    if (_messages.isEmpty) {
      _messages.add(
        CopilotMessage(
          id: 'welcome_msg',
          text: 'Bwana Yesu asifiwe! Mimi ni Sayuni Copilot. '
              'Ninaweza kukusaidia kubadili theme (Giza au Mchana), kutafuta na kuagiza vitabu vya Tenzi na Biblia, '
              'kufungua nyimbo au kukusaidia kwa maombi na ratiba za ibada. Niambie nikusaidie nini leo?',
          isUser: false,
          timestamp: DateTime.now(),
          isOffline: true,
        ),
      );
      notifyListeners();
    }
  }

  Future<void> _loadSavedHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List;
        _messages.clear();
        for (final item in list) {
          _messages.add(CopilotMessage.fromJson(Map<String, dynamic>.from(item)));
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to load chat history: $e');
    }
  }

  Future<void> _persistHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final serialized = jsonEncode(_messages.map((m) => m.toJson()).toList());
      await prefs.setString(_storageKey, serialized);
    } catch (e) {
      debugPrint('Failed to save chat history: $e');
    }
  }

  Future<void> clearHistory() async {
    _messages.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    await init();
    notifyListeners();
  }

  /// Main method: handles user query with online Vercel Groq proxy + seamless offline fallback
  Future<CopilotMessage> sendMessage(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) {
      return _messages.last;
    }

    final userMsg = CopilotMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      text: clean,
      isUser: true,
      timestamp: DateTime.now(),
    );

    _messages.add(userMsg);
    _isLoading = true;
    notifyListeners();

    CopilotMessage botResponse;

    try {
      // 1. Try Live Vercel Serverless Endpoint (Mercury 2.5 + Groq failover, zero keys in APK)
      final onlineResult = await _callOnlineProxy(clean, userMsg);
      if (onlineResult != null) {
        botResponse = onlineResult;
      } else {
        // Fallback to local offline engine
        botResponse = _runLocalEngine(clean);
      }
    } catch (_) {
      // If network offline or failed, seamlessly fall back to local rule engine
      botResponse = _runLocalEngine(clean);
    }

    _isLoading = false;
    _messages.add(botResponse);
    await _persistHistory();
    notifyListeners();

    // Automatically execute safe actions like theme switching immediately
    if (botResponse.actionType == CopilotActionType.changeTheme && !botResponse.isActionExecuted) {
      await executeAction(botResponse);
    }

    return botResponse;
  }

  Future<CopilotMessage?> _callOnlineProxy(String query, CopilotMessage currentUserMsg) async {
    try {
      // Prepare history slice: strictly the most recent 4 messages prior to the current user query
      final pastMessages = _messages
          .where((m) => m.id != 'welcome_msg' && m.id != currentUserMsg.id)
          .toList();
      final recentHistory = pastMessages.length > 4
          ? pastMessages.sublist(pastMessages.length - 4)
          : pastMessages;

      final history = recentHistory
          .map((m) => {
                'role': m.isUser ? 'user' : 'assistant',
                'content': m.text,
              })
          .toList();

      final response = await http
          .post(
            Uri.parse(_apiEndpoint),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'message': query,
              'history': history,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['ok'] == true) {
          final actionStr = data['action'] as String? ?? 'none';
          CopilotActionType actionType = CopilotActionType.none;
          final normalized = actionStr.replaceAll('_', '').toLowerCase();
          for (final val in CopilotActionType.values) {
            if (val.name.toLowerCase() == normalized) {
              actionType = val;
              break;
            }
          }

          return CopilotMessage(
            id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
            text: data['reply'] ?? 'Ubarikiwe katika Sayuni.',
            isUser: false,
            timestamp: DateTime.now(),
            actionType: actionType,
            actionData: Map<String, dynamic>.from(data['actionData'] ?? {}),
            isOffline: false,
            // The server tells us whether the answer rests on a lookup. Both
            // facts are kept: the links, and whether there were any.
            sources: (data['sources'] as List?)
                    ?.whereType<Map>()
                    .map((m) =>
                        CopilotSource.fromJson(Map<String, dynamic>.from(m)))
                    .toList() ??
                const [],
            isGrounded: data['grounded'] == true,
          );
        }
      } else if (response.statusCode == 429) {
        debugPrint('SayuniCopilot rate limit reached: ${response.body}');
        return CopilotMessage(
          id: 'bot_ratelimit_${DateTime.now().millisecondsSinceEpoch}',
          text: 'Umetuma maombi mengi mno kwa muda mfupi. Tafadhali subiri sekunde chache kabla ya kuuliza tena.',
          isUser: false,
          timestamp: DateTime.now(),
          actionType: CopilotActionType.none,
          isOffline: false,
        );
      } else {
        debugPrint('SayuniCopilot online HTTP returned ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      debugPrint('Online copilot unreachable, switching to offline: $e');
    }
    return null;
  }

  CopilotMessage _runLocalEngine(String query) {
    final localResult = LocalFaithAiEngine.processQuery(query);

    return CopilotMessage(
      id: 'bot_offline_${DateTime.now().millisecondsSinceEpoch}',
      text: localResult.reply,
      isUser: false,
      timestamp: DateTime.now(),
      actionType: localResult.actionType,
      actionData: localResult.actionData,
      isOffline: true,
    );
  }

  /// Executes an action triggered by the AI
  Future<bool> executeAction(CopilotMessage message) async {
    AppHaptics.lightImpact();

    switch (message.actionType) {
      case CopilotActionType.changeTheme:
        final mode = message.actionData['mode']?.toString().toLowerCase();
        if (mode == 'dark') {
          await ChurchThemeService().setThemeMode(ThemeMode.dark);
        } else if (mode == 'light') {
          await ChurchThemeService().setThemeMode(ThemeMode.light);
        } else {
          // Liturgical Gold / Default Dark
          await ChurchThemeService().setThemeMode(ThemeMode.dark);
        }
        message.isActionExecuted = true;
        notifyListeners();
        return true;

      case CopilotActionType.orderProduct:
        message.isActionExecuted = true;
        notifyListeners();
        return true;

      default:
        message.isActionExecuted = true;
        notifyListeners();
        return true;
    }
  }

  /// Places a book order and records it locally
  Future<bool> placeBookOrder({
    required String productTitle,
    required String priceFormatted,
    required String buyerName,
    required String buyerPhone,
    required String branch,
    String? notes,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existingRaw = prefs.getString(_ordersKey);
      final List orders = existingRaw != null ? jsonDecode(existingRaw) : [];

      final orderId = 'ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

      final orderData = {
        'orderId': orderId,
        'productTitle': productTitle,
        'price': priceFormatted,
        'buyerName': buyerName,
        'buyerPhone': buyerPhone,
        'branch': branch,
        'notes': notes ?? '',
        'status': 'Imepokelewa (Inasubiri Kuchukuliwa)',
        'createdAt': DateTime.now().toIso8601String(),
      };

      orders.insert(0, orderData);
      await prefs.setString(_ordersKey, jsonEncode(orders));

      // Append confirmation message in chat
      _messages.add(
        CopilotMessage(
          id: 'ord_conf_${DateTime.now().millisecondsSinceEpoch}',
          text: 'Hongera ndugu $buyerName! Oda yako namba **$orderId** ya "$productTitle" imepokelewa kikamilifu kwa ajili ya tawi la **$branch**.\n'
              'Mhudumu wa ofisi ya Sayuni atawasiliana nawe kupitia $buyerPhone kukukabidhi kitabu chako.',
          isUser: false,
          timestamp: DateTime.now(),
          isOffline: true,
        ),
      );
      await _persistHistory();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error placing book order: $e');
      return false;
    }
  }
}
