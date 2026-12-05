import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Listens for incoming files, screenshots, PDFs, or text shared from other apps.
class ShareReceiverService {
  StreamSubscription<List<SharedMediaFile>>? _subscription;

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> start({
    required Future<void> Function(List<SharedMediaFile> files) onFilesReceived,
  }) async {
    if (!_isMobile) return;

    _subscription?.cancel();
    _subscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (files) async {
        if (files.isNotEmpty) {
          await onFilesReceived(files);
        }
      },
      onError: (_) {},
    );

    try {
      final initial = await ReceiveSharingIntent.instance.getInitialMedia();
      if (initial.isNotEmpty) {
        await onFilesReceived(initial);
        await ReceiveSharingIntent.instance.reset();
      }
    } catch (_) {
      // Ignore platform channel errors in unsupported environments.
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
