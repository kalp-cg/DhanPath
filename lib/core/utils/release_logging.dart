import 'package:flutter/foundation.dart';

/// debugPrint is not stripped in release and lands in logcat; logs in this app
/// carry SMS bodies, amounts and payees. Call at every isolate entry point.
void silenceLogsInRelease() {
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
}
