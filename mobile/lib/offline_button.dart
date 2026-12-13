// The "Offline" switch: opens the on-device app, which fills forms with no internet
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'strings.dart';
import 'theme.dart';

class OfflineButton extends StatelessWidget {
  final String lang;

  /// Runs before the switch, to stop the voice and the microphone
  final Future<void> Function()? beforeOpen;

  /// Icon only, for the crowded top bar of the chat
  final bool compact;
  const OfflineButton({super.key, required this.lang, this.beforeOpen, this.compact = false});

  static const _channel = MethodChannel('fillyyy/keyboard');

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      await beforeOpen?.call();
      opened = await _channel.invokeMethod<bool>('openOffline') == true;
    } catch (_) {}
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(tr(lang, 'offlineMissing'))));
  }

  @override
  Widget build(BuildContext context) => compact
      ? IconButton(
          onPressed: () => _open(context),
          tooltip: tr(lang, 'offline'),
          icon: const Icon(Icons.cloud_off_outlined, color: ink),
          visualDensity: VisualDensity.compact,
        )
      : TextButton.icon(
        onPressed: () => _open(context),
        icon: const Icon(Icons.cloud_off_outlined, size: 18),
        label: Text(tr(lang, 'offline')),
        style: TextButton.styleFrom(
          foregroundColor: ink,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          visualDensity: VisualDensity.compact,
        ),
      );
}
