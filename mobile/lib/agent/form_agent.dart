// The conversation agent the fill screen uses: Gemini Nano through AICore on phones that have it (Phase 0: 32/34
// correct, about 1.3 s). Without it the app keeps the guided flow. The agent only proposes actions;
// Session.applyAgent checks every value and keeps the rules.

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Turns what the person said into proposed actions.
abstract class FormAgent {
  /// Short name to show, e.g. "nano-v4-fast".
  String get name;

  /// [masked] is the person's words with every number replaced by a `<NUM_n>` token: numbers never reach a model.
  Future<AgentReply> reply(AgentState state, MaskedText masked);

  /// One or two short sentences on what to write in [field] and where to find it, for fields without help text.
  /// Sees only the form and the field, never an answer.
  Future<String> explain(FormSkill form, SkillField field, Lang lang);
}

/// Gemini Nano with native function calling, through android/app/.../AiCoreBridge.kt.
class NanoAgent implements FormAgent {
  static const _channel = MethodChannel('filee/aicore');
  NanoAgent._(this.name);

  /// For the Phase 0 bench, which checks AICore itself first.
  NanoAgent.forBench() : name = 'bench';

  @override
  final String name;

  /// The agent if this phone's AICore has a model with function calling, else null (the app then uses the guided
  /// flow). Never downloads anything itself.
  static Future<NanoAgent?> create() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final s = await _channel.invokeMapMethod<String, Object?>('status', {'stage': 'stable'});
      final features = (s?['features'] as List?) ?? const [];
      if (s?['status'] != 'available' || !features.contains('function_calling')) {
        debugPrint('Filee: no on-device agent ($s)');
        return null;
      }
      await _channel.invokeMethod('warmup', {'stage': 'stable'});
      return NanoAgent._('${s?['model']}');
    } catch (e) {
      debugPrint('Filee: no on-device agent ($e)');
      return null;
    }
  }

  @override
  Future<AgentReply> reply(AgentState state, MaskedText masked) async =>
      parseAgentReply(await replyJson(state, masked), state.form);

  @override
  Future<String> explain(FormSkill form, SkillField field, Lang lang) async {
    final out = await _channel.invokeMapMethod<String, Object?>('generate', {
      'stage': 'stable',
      'system': 'You help a person in India fill the form "${form.title.en}". Answer in ${lang == Lang.hi ? 'Hindi, in Devanagari script' : 'simple English'}, '
          'in one or two short sentences: what to write in the field and where to find it. No greeting.',
      'user': 'Field: ${field.label.en} (${field.label.hi}), type ${field.type}.',
      'temperature': 0.0,
      'topK': 1,
      'maxTokens': 80,
    });
    return '${out?['text'] ?? ''}'.trim();
  }

  /// The reply as the JSON [parseAgentReply] reads (the bench scores this text).
  ///
  /// At the review, a sentence with a number but no change (`mujhe actually <NUM_1> nikalna hai`) gets one more
  /// try with the hint that it changes an answer: Nano tends to ask back instead, and a "yes" to that question
  /// at the review would finish the form.
  Future<String> replyJson(AgentState state, MaskedText masked) async {
    var json = await _call(state, masked.text);
    if (state.reviewing && masked.text.contains('<NUM_') && !_fills(json, state.form)) {
      json = await _call(state, '${masked.text}\n(The user is changing one of the answers. Call set_field for the field this value belongs to.)');
    }
    return json;
  }

  static bool _fills(String json, FormSkill form) {
    try {
      return parseAgentReply(json, form).actions.any((a) => a.tool == 'set_field');
    } on FormatException {
      return false;
    }
  }

  Future<String> _call(AgentState state, String user) async {
    final out = await _channel.invokeMapMethod<String, Object?>('generate', {
          'stage': 'stable',
          'system': agentSystemPrompt(state, toolCalling: true),
          'user': user,
          'temperature': 0.0,
          'topK': 1,
          'maxTokens': 200,
          'tools': agentFunctionDeclarations(state.form),
          'maxRounds': 4,
        }) ??
        const {};
    final calls = [
      for (final c in (out['calls'] as List? ?? const []).cast<Map<Object?, Object?>>())
        (name: '${c['name']}', args: {for (final e in (c['args'] as Map).entries) '${e.key}': '${e.value}'}),
    ];
    return replyFromCalls(calls, '${out['text'] ?? ''}');
  }
}
