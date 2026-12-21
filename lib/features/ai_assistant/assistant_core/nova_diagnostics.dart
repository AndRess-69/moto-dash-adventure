import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum NovaDiagnosticSource { microphone, text, other }

enum NovaDiagnosticPolicyDecision {
  notApplicable,
  allowed,
  denied,
  requiresConfirmation,
  userCancelled,
}

@immutable
class NovaInteractionMetadata {
  const NovaInteractionMetadata({
    this.source = NovaDiagnosticSource.other,
    this.recognitionDurationMs,
    this.sttErrorCode,
    this.sttErrorMessage,
  });

  final NovaDiagnosticSource source;
  final int? recognitionDurationMs;
  final String? sttErrorCode;
  final String? sttErrorMessage;
}

@immutable
class NovaDiagnosticRecord {
  const NovaDiagnosticRecord({
    required this.at,
    required this.source,
    required this.recognizedText,
    required this.intent,
    required this.parameters,
    required this.responseFromLocalEngine,
    required this.response,
    this.action,
    this.actionResult,
    this.policyDecision = NovaDiagnosticPolicyDecision.notApplicable,
    this.policyReason,
    this.sttErrorCode,
    this.sttErrorMessage,
    this.ttsErrorCode,
    this.ttsErrorMessage,
    this.recognitionDurationMs,
    this.processingDurationMs,
    this.responseDurationMs,
  });

  final DateTime at;
  final NovaDiagnosticSource source;
  final String recognizedText;
  final String intent;
  final Map<String, String> parameters;
  final bool responseFromLocalEngine;
  final String response;
  final String? action;
  final String? actionResult;
  final NovaDiagnosticPolicyDecision policyDecision;
  final String? policyReason;
  final String? sttErrorCode;
  final String? sttErrorMessage;
  final String? ttsErrorCode;
  final String? ttsErrorMessage;
  final int? recognitionDurationMs;
  final int? processingDurationMs;
  final int? responseDurationMs;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'source': source.name,
    'recognizedText': recognizedText,
    'intent': intent,
    'parameters': parameters,
    'responseFromLocalEngine': responseFromLocalEngine,
    'response': response,
    'action': action,
    'actionResult': actionResult,
    'policyDecision': policyDecision.name,
    'policyReason': policyReason,
    'sttErrorCode': sttErrorCode,
    'sttErrorMessage': sttErrorMessage,
    'ttsErrorCode': ttsErrorCode,
    'ttsErrorMessage': ttsErrorMessage,
    'recognitionDurationMs': recognitionDurationMs,
    'processingDurationMs': processingDurationMs,
    'responseDurationMs': responseDurationMs,
  };

  static NovaDiagnosticRecord? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final at = DateTime.tryParse(value['at'] as String? ?? '');
    if (at == null) return null;
    final rawParameters = value['parameters'];
    final parameters = <String, String>{
      if (rawParameters is Map)
        for (final entry in rawParameters.entries)
          '${entry.key}': '${entry.value}',
    };
    return NovaDiagnosticRecord(
      at: at,
      source: _parseEnum(
        NovaDiagnosticSource.values,
        value['source'],
        NovaDiagnosticSource.other,
      ),
      recognizedText: value['recognizedText'] as String? ?? '',
      intent: value['intent'] as String? ?? 'unknown',
      parameters: Map.unmodifiable(parameters),
      responseFromLocalEngine:
          value['responseFromLocalEngine'] as bool? ?? true,
      response: value['response'] as String? ?? '',
      action: value['action'] as String?,
      actionResult: value['actionResult'] as String?,
      policyDecision: _parseEnum(
        NovaDiagnosticPolicyDecision.values,
        value['policyDecision'],
        NovaDiagnosticPolicyDecision.notApplicable,
      ),
      policyReason: value['policyReason'] as String?,
      sttErrorCode: value['sttErrorCode'] as String?,
      sttErrorMessage: value['sttErrorMessage'] as String?,
      ttsErrorCode: value['ttsErrorCode'] as String?,
      ttsErrorMessage: value['ttsErrorMessage'] as String?,
      recognitionDurationMs: _parseDuration(value['recognitionDurationMs']),
      processingDurationMs: _parseDuration(value['processingDurationMs']),
      responseDurationMs: _parseDuration(value['responseDurationMs']),
    );
  }

  static T _parseEnum<T extends Enum>(List<T> values, Object? raw, T fallback) {
    if (raw is! String) return fallback;
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return fallback;
  }

  static int? _parseDuration(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return null;
  }
}

class NovaDiagnosticDraft {
  NovaDiagnosticDraft({
    required this.at,
    required this.source,
    required this.recognizedText,
    this.sttErrorCode,
    this.sttErrorMessage,
    this.recognitionDurationMs,
  });

  final DateTime at;
  final NovaDiagnosticSource source;
  final String recognizedText;
  final String? sttErrorCode;
  final String? sttErrorMessage;
  final int? recognitionDurationMs;

  String intent = 'unknown';
  Map<String, String> parameters = const <String, String>{};
  bool responseFromLocalEngine = true;
  String response = '';
  String? action;
  String? actionResult;
  NovaDiagnosticPolicyDecision policyDecision =
      NovaDiagnosticPolicyDecision.notApplicable;
  String? policyReason;
  String? ttsErrorCode;
  String? ttsErrorMessage;
  DateTime? processingFinishedAt;
  DateTime? responseFinishedAt;
  bool sensitiveResult = false;
}

class NovaDiagnosticPrivacy {
  static const omitted = '[omitido por privacidad]';

  static bool isSensitiveAction(String? action) {
    if (action == null) return false;
    return action.startsWith('whatsapp') || action == 'openNotifications';
  }

  static String scrub(String value, {bool sensitive = false}) {
    if (sensitive) return omitted;
    var result = value.trim();
    result = result.replaceAllMapped(
      RegExp(
        r'(api[_-]?key|token|password|contrase[ñn]a|secret)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}: $omitted',
    );
    result = result.replaceAllMapped(
      RegExp(r'\bsk-[A-Za-z0-9_-]{10,}\b'),
      (_) => omitted,
    );
    return result;
  }

  static String? scrubNullable(String? value, {bool sensitive = false}) {
    if (value == null) return null;
    return scrub(value, sensitive: sensitive);
  }
}

class NovaDiagnosticStore extends StateNotifier<List<NovaDiagnosticRecord>> {
  NovaDiagnosticStore() : super(const <NovaDiagnosticRecord>[]) {
    unawaited(load());
  }

  static const storageKey = 'nova_diagnostic_history_v1';
  static const maxRecords = 200;

  Future<void> _write = Future.value();

  List<NovaDiagnosticRecord> get records => state;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      if (!mounted) return;
      state = const <NovaDiagnosticRecord>[];
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException();
      final records = <NovaDiagnosticRecord>[];
      for (final item in decoded) {
        final record = NovaDiagnosticRecord.tryFromJson(item);
        if (record != null) records.add(record);
      }
      if (!mounted) return;
      state = List.unmodifiable(records.take(maxRecords));
    } on FormatException {
      if (!mounted) return;
      state = const <NovaDiagnosticRecord>[];
    }
  }

  void add(NovaDiagnosticRecord record) {
    state = List.unmodifiable(
      <NovaDiagnosticRecord>[record, ...state].take(maxRecords),
    );
    unawaited(_persist());
  }

  Future<void> clear() async {
    state = const <NovaDiagnosticRecord>[];
    await _persist();
  }

  Future<void> persistNow() => _persist();

  Future<void> _persist() {
    final snapshot = state;
    _write = _write.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        storageKey,
        jsonEncode(snapshot.map((record) => record.toJson()).toList()),
      );
    });
    return _write;
  }
}

class NovaDiagnosticLogger {
  const NovaDiagnosticLogger(this._store);

  final NovaDiagnosticStore _store;

  void record(NovaDiagnosticRecord record) => _store.add(record);

  void recordFromDraft(NovaDiagnosticDraft draft) {
    final sensitive =
        draft.sensitiveResult ||
        NovaDiagnosticPrivacy.isSensitiveAction(draft.action);
    record(
      NovaDiagnosticRecord(
        at: draft.at,
        source: draft.source,
        recognizedText: NovaDiagnosticPrivacy.scrub(draft.recognizedText),
        intent: draft.intent,
        parameters: Map.unmodifiable(draft.parameters),
        responseFromLocalEngine: draft.responseFromLocalEngine,
        response: NovaDiagnosticPrivacy.scrub(
          draft.response,
          sensitive: sensitive,
        ),
        action: draft.action,
        actionResult: NovaDiagnosticPrivacy.scrubNullable(
          draft.actionResult,
          sensitive: sensitive,
        ),
        policyDecision: draft.policyDecision,
        policyReason: NovaDiagnosticPrivacy.scrubNullable(draft.policyReason),
        sttErrorCode: draft.sttErrorCode,
        sttErrorMessage: NovaDiagnosticPrivacy.scrubNullable(
          draft.sttErrorMessage,
        ),
        ttsErrorCode: draft.ttsErrorCode,
        ttsErrorMessage: NovaDiagnosticPrivacy.scrubNullable(
          draft.ttsErrorMessage,
        ),
        recognitionDurationMs: draft.recognitionDurationMs,
        processingDurationMs: draft.processingFinishedAt
            ?.difference(draft.at)
            .inMilliseconds,
        responseDurationMs: draft.responseFinishedAt
            ?.difference(draft.processingFinishedAt ?? draft.at)
            .inMilliseconds,
      ),
    );
  }
}

final novaDiagnosticStoreProvider =
    StateNotifierProvider<NovaDiagnosticStore, List<NovaDiagnosticRecord>>((
      ref,
    ) {
      return NovaDiagnosticStore();
    });

final novaDiagnosticLoggerProvider = Provider<NovaDiagnosticLogger>((ref) {
  return NovaDiagnosticLogger(ref.read(novaDiagnosticStoreProvider.notifier));
});
