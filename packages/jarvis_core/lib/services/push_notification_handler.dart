/// Abstraction over remote push notifications so shared code never depends
/// on a specific push provider (Firebase, etc.) - only the app shell that
/// actually wants real push (currently the Android build) needs that
/// dependency, and wires its own implementation in here.
abstract class PushNotificationHandler {
  void Function(Map<String, dynamic> data)? onNotificationTapped;

  Future<void> init();
}

/// Default used by any app shell that doesn't wire up real push - e.g. the
/// Windows build, which has no Firebase dependency at all (Firebase's
/// Windows C++ SDK doesn't link against this toolchain's MSVC STL, hence
/// the separate app-shell split in the first place).
class NoopPushNotificationHandler implements PushNotificationHandler {
  @override
  void Function(Map<String, dynamic> data)? onNotificationTapped;

  @override
  Future<void> init() async {}
}
