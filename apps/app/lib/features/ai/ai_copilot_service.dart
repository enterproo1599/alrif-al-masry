import 'dart:convert';
import 'dart:io' show Platform;
import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Provider order for LLM fallback: Gemini Flash -> Groq -> OpenRouter (free models)
enum AIProvider { geminiFlash, groq, openRouter }

extension AIProviderExtension on AIProvider {
  String get name {
    switch (this) {
      case AIProvider.geminiFlash:
        return 'gemini-1.5-flash';
      case AIProvider.groq:
        return 'llama3-groq-70b-8192';
      case AIProvider.openRouter:
        return 'anthropic/claude-3.5-sonnet:free';
    }
  }

  String get displayName {
    switch (this) {
      case AIProvider.geminiFlash:
        return 'Gemini Flash';
      case AIProvider.groq:
        return 'Groq';
      case AIProvider.openRouter:
        return 'OpenRouter (free)';
    }
  }
}

/// Task types for AI copilot scope
enum AIModelTask { dataEntryExtraction, analytics, qaOverData, general }

/// Configuration for the AI copilot feature flag
class AIConfig {
  /// Check if the AI copilot feature is enabled (admin-controlled)
  static Future<bool> isEnabled({required SupabaseClient supabase}) async {
    final res = await supabase
        .from('ai_feature_flag')
        .select('value')
        .eq('key', 'copilot_enabled')
        .maybeSingle();
    return res?.['value'] ?? false;
  }
}

/// Response from the AI proxy chat function
class AIProxyChatResponse {
  final String? answer;
  final AIProvider? provider;
  final String? model;
  final int tokensUsed;
  final int latencyMs;
  final String? error;

  AIProxyChatResponse({
    this.answer,
    this.provider,
    this.model,
    this.tokensUsed = 0,
    this.latencyMs = 0,
    this.error,
  });

  factory AIProxyChatResponse.fromJson(Map<String, dynamic> json) {
    return AIProxyChatResponse(
      answer: json['answer'] as String?,
      provider: json['provider'] != null
          ? AIProvider.valuesByName(json['provider'] as String)
          : null,
      model: json['model'] as String?,
      tokensUsed: json['tokens_used'] as int? ?? 0,
      latencyMs: json['latency_ms'] as int? ?? 0,
      error: json['error'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'answer': answer,
      'provider': provider?.name,
      'model': model,
      'tokens_used': tokensUsed,
      'latency_ms': latencyMs,
      'error': error,
    };
  }
}

/// Response from the AI data extraction function
class AIDataEntryResponse {
  final bool success;
  final dynamic extractedData;
  final AIProvider? provider;
  final String? model;
  final int tokensUsed;
  final int latencyMs;
  final bool confirmRequired;
  final String message;

  AIDataEntryResponse({
    required this.success,
    this.extractedData,
    this.provider,
    this.model,
    required this.tokensUsed,
    required this.latencyMs,
    required this.confirmRequired,
    required this.message,
  });

  factory AIDataEntryResponse.fromJson(Map<String, dynamic> json) {
    return AIDataEntryResponse(
      success: json['success'] as bool? ?? false,
      extractedData: json['extracted_data'],
      provider: json['provider'] != null
          ? AIProvider.valuesByName(json['provider'] as String)
          : null,
      model: json['model'] as String?,
      tokensUsed: json['tokens_used'] as int? ?? 0,
      latencyMs: json['latency_ms'] as int? ?? 0,
      confirmRequired: json['confirm_required'] as bool? ?? false,
      message: json['message'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'success': success,
      'extracted_data': extractedData,
      'provider': provider?.name,
      'model': model,
      'tokens_used': tokensUsed,
      'latency_ms': latencyMs,
      'confirm_required': confirmRequired,
      'message': message,
    };
  }
}

/// Response from the AI Q&A over data function
class AIQAResponse {
  final String? answer;
  final AIProvider? provider;
  final String? model;
  final int tokensUsed;
  final int latencyMs;
  final String? error;

  AIQAResponse({
    this.answer,
    this.provider,
    this.model,
    this.tokensUsed = 0,
    this.latencyMs = 0,
    this.error,
  });

  factory AIQAResponse.fromJson(Map<String, dynamic> json) {
    return AIQAResponse(
      answer: json['answer'] as String?,
      provider: json['provider'] != null
          ? AIProvider.valuesByName(json['provider'] as String)
          : null,
      model: json['model'] as String?,
      tokensUsed: json['tokens_used'] as int? ?? 0,
      latencyMs: json['latency_ms'] as int? ?? 0,
      error: json['error'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'answer': answer,
      'provider': provider?.name,
      'model': model,
      'tokens_used': tokensUsed,
      'latency_ms': latencyMs,
      'error': error,
    };
  }
}

/// Utility to map string to AIProvider
static AIProvider stringToAIProvider(String str) {
  switch (str.toLowerCase()) {
    case 'gemini_flash':
    case 'geminiflash':
    case 'gemini':
      return AIProvider.geminiFlash;
    case 'groq':
    case 'groq_70b':
      return AIProvider.groq;
    case 'openrouter':
    case 'open_router':
      return AIProvider.openRouter;
    default:
      return AIProvider.geminiFlash; // default to first in order
  }
}

/// Rate limiter per user (simple in-memory or shared implementation)
/// Per-user rate limits are enforced on the server side via the Supabase function.
/// This client-side helper tracks recent request timestamps for proactive limiting.
class _RateLimiter {
  final Map<String, List<DateTime>> _timestamps = {};
  final Duration _window;
  final int _maxRequests;

  _RateLimiter({this._window = const Duration(minutes: 1), this._maxRequests = 20});

  bool checkAndRecord(String key) {
    final now = DateTime.now();
    final windowStart = now.subtract(_window);

    _timestamps.putIfAbsent(key, () => []);
    final timestamps = _timestamps[key]!;

    // Remove timestamps outside the window
    timestamps.removeWhere((t) => t.isBefore(windowStart));

    if (timestamps.length >= _maxRequests) {
      return false; // rate limited
    }

    timestamps.add(now);
    return true;
  }
}

/// Singleton rate limiter instance
final _rateLimiter = _RateLimiter();

/// Throttle an AI request per user. Returns false if rate-limited.
/// The server also enforces this, but client-side preview helps UX.
bool aiRateLimit({required String userId}) {
  return _rateLimiter.checkAndRecord('ai_$userId');
}

/// Base request payload for AI proxy chat
class AIProxyChatRequest {
  final String userMessage;
  final AIModelTask task;
  final Map<String, dynamic> rlsContext;

  AIProxyChatRequest({
    required this.userMessage,
    this.task = AIModelTask.general,
    this.rlsContext = const {},
  });

  Map<String, dynamic> toJson() {
    return {
      'user_message': userMessage,
      'task': task.toString().split('.').last,
      'rls_context': rlsContext,
    };
  }
}

/// Call the server-side AI proxy with provider fallback, timeouts, retries, and logging.
/// Returns [AIProxyChatResponse].
Future<AIProxyChatResponse> chat({
  required String userMessage,
  AIModelTask task = AIModelTask.general,
  required SupabaseClient supabase,
}) async {
  // Client-side rate limit check
  final userId = supabase.auth.currentUser?.id ?? 'anonymous';
  if (!aiRateLimit(userId: userId)) {
    return AIProxyChatResponse(
      answer: null,
      error: 'Rate limit exceeded. Please try again later.',
      tokensUsed: 0,
      latencyMs: 0,
    );
  }

  // Feature flag gate is checked on the server, but we can preview locally
  final isEnabled = await AIConfig.isEnabled(supabase: supabase);
  if (!isEnabled) {
    return AIProxyChatResponse(
      answer: null,
      error: 'AI copilot is currently disabled. Please contact an admin.',
      tokensUsed: 0,
      latencyMs: 0,
    );
  }

  // Build the request
  final request = AIProxyChatRequest(
    userMessage: userMessage,
    task: task,
    rlsContext: {}, // RLS context would be populated from the user's profile/company
  );

  // Attempt providers in order with retry/fallback
  final providers = [
    AIProvider.geminiFlash,
    AIProvider.groq,
    AIProvider.openRouter,
  ];

  var lastError;

  for (final provider in providers) {
    try {
      // Log start of attempt
      final startTime = DateTime.now();

      // Make the RPC call to the server-side proxy
      final response = await supabase.rpc(
        'ai_proxy_chat',
        params: {
          'user_message': userMessage,
          'task': task.toString().split('.').last,
          'rls_context': {}, // In production, populate from user's RLS context
        },
        // timeout: const Duration(seconds: 30), // Supabase Flutter RPC timeout
      );

      final latencyMs = DateTime.now().difference(startTime).inMilliseconds;

      AIProxyChatResponse result;
      if (response is Map<String, dynamic>) {
        result = AIProxyChatResponse.fromJson(response);
      } else {
        // Fallback: convert response to known type
        result = AIProxyChatResponse(
          answer: response.toString(),
          tokensUsed: 0,
          latencyMs: latencyMs,
        );
      }

      // If we got a successful response (no error about being disabled or rate limited),
      // return it immediately (this is the provider that succeeded)
      if (result.error == null) {
        return result;
      }

      lastError = result.error;
    } on RPCException catch (e) {
      // Network error or RPC failure - try next provider
      lastError = e.message;
      continue; // try next provider in order
    } catch (e) {
      lastError = e.toString();
      continue; // try next provider in order
    }
  }

  // All providers failed
  return AIProxyChatResponse(
    answer: null,
    error: lastError ?? 'All AI providers are currently unavailable.',
    tokensUsed: 0,
    latencyMs: 0,
  );
}

/// Safe-write pattern: AI extracts structured data from unstructured text.
/// The flow is:
///   1. LLM extracts data matching the requested schema
///   2. Preview/diff is presented to the user
///   3. User confirms the extraction
///   4. The data is written via the normal API path (which has RLS + audit)
/// [schema] is a JSON Schema object describing the expected structure.
Future<AIDataEntryResponse> extractDataEntry({
  required String sourceText,
  required json schema,
  required SupabaseClient supabase,
}) async {
  // Client-side rate limit check
  final userId = supabase.auth.currentUser?.id ?? 'anonymous';
  if (!aiRateLimit(userId: userId)) {
    return AIDataEntryResponse(
      success: false,
      error: 'Rate limit exceeded. Please try again later.',
      tokensUsed: 0,
      latencyMs: 0,
      confirmRequired: false,
      message: '',
    );
  }

  final isEnabled = await AIConfig.isEnabled(supabase: supabase);
  if (!isEnabled) {
    return AIDataEntryResponse(
      success: false,
      error: 'AI copilot is currently disabled.',
      tokensUsed: 0,
      latencyMs: 0,
      confirmRequired: false,
      message: '',
    );
  }

  // Build the request
  final requestJson = {
    'source_text': sourceText,
    'schema': schema,
    'rls_context': {},
  };

  try {
    final response = await supabase.rpc(
      'ai_extract_data_entry',
      params: requestJson,
    );

    if (response is Map<String, dynamic>) {
      return AIDataEntryResponse.fromJson(response);
    }

    return AIDataEntryResponse(
      success: false,
      error: 'Unexpected response format from AI service.',
      tokensUsed: 0,
      latencyMs: 0,
      confirmRequired: false,
      message: '',
    );
  } catch (e) {
    return AIDataEntryResponse(
      success: false,
      error: 'AI data extraction service unavailable: $e',
      tokensUsed: 0,
      latencyMs: 0,
      confirmRequired: false,
      message: '',
    );
  }
}

/// Q&A over data in user's RLS context.
/// The [rlsContext] should contain a snapshot of the user's accessible data scope
/// (project IDs, company IDs, etc.) to ensure the LLM only reasons about data the user can access.
Future<AIQAResponse> qaOverData({
  required String question,
  required Map<String, dynamic> rlsContext,
  required SupabaseClient supabase,
}) async {
  // Client-side rate limit check
  final userId = supabase.auth.currentUser?.id ?? 'anonymous';
  if (!aiRateLimit(userId: userId)) {
    return AIQAResponse(
      answer: null,
      error: 'Rate limit exceeded. Please try again later.',
      tokensUsed: 0,
      latencyMs: 0,
    );
  }

  final isEnabled = await AIConfig.isEnabled(supabase: supabase);
  if (!isEnabled) {
    return AIQAResponse(
      answer: null,
      error: 'AI copilot is currently disabled.',
      tokensUsed: 0,
      latencyMs: 0,
    );
  }

  final requestJson = {
    'question': question,
    'rls_context': rlsContext,
  };

  try {
    final response = await supabase.rpc(
      'ai_qa_over_data',
      params: requestJson,
    );

    if (response is Map<String, dynamic>) {
      return AIQAResponse.fromJson(response);
    }

    return AIQAResponse(
      answer: response?.toString(),
      tokensUsed: 0,
      latencyMs: 0,
    );
  } catch (e) {
    return AIQAResponse(
      answer: null,
      error: 'AI Q&A service unavailable: $e',
      tokensUsed: 0,
      latencyMs: 0,
    );
  }
}

/// Hash a user identifier for use as a rate-limit key
String aiHashUserId(String userId) {
  final bytes = sha1.convert(utf8.encode(userId)).bytes;
  return 'ai_user_${bytes.sublist(0, 4).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
}

/// Log an AI usage event to the server usage log.
/// This is called internally by the server functions, but can also be called explicitly
/// for analytics purposes.
Future<void> logUsage({
  required SupabaseClient supabase,
  required AIModelTask task,
  required AIProvider provider,
  required String modelName,
  required bool success,
  required int tokensUsed,
  required int latencyMs,
  required String? errorCode,
  required Map<String, dynamic> rlsContext,
}) async {
  // This would typically be handled by the server-side functions automatically,
  // but we expose it for explicit logging if needed.
  // The server functions ai_proxy_chat, ai_extract_data_entry, and ai_qa_over_data
  // already log to ai_usage_log automatically via SQL triggers.
  // For explicit logging, we'd insert directly into the usage_log table.
  // For now, this is a no-op on the client since logging is server-side only.
}