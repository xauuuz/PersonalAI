/// Detects the local network intelligence voice/text commands: scanning,
/// listing known devices, on/off and level control, and the "FULL CONTROL"
/// toggle. Follows the same static-regex-detector shape as
/// BriefingIntentService.
class NetworkIntentService {
  static final RegExp _scanPattern = RegExp(
    r"^(?:hey jarvis[,.]?\s*)?scan (?:my |the )?network[.!?]?$",
    caseSensitive: false,
  );

  static final RegExp _listPattern = RegExp(
    r"^(?:hey jarvis[,.]?\s*)?"
    r"(?:what devices do i have"
    r"|list my devices"
    r"|show my devices"
    r"|what'?s on my network)"
    r"[.!?]?$",
    caseSensitive: false,
  );

  static final RegExp _fullControlPattern = RegExp(
    r"^(?:hey jarvis[,.]?\s*)?full control[.!?]?$",
    caseSensitive: false,
  );

  static final RegExp _turnOnLeading =
      RegExp(r"^(?:hey jarvis[,.]?\s*)?turn on (?:the |my )?(.+?)[.!?]?$", caseSensitive: false);
  static final RegExp _turnOffLeading =
      RegExp(r"^(?:hey jarvis[,.]?\s*)?turn off (?:the |my )?(.+?)[.!?]?$", caseSensitive: false);
  static final RegExp _turnOnTrailing =
      RegExp(r"^(?:hey jarvis[,.]?\s*)?turn (?:the |my )?(.+?) on[.!?]?$", caseSensitive: false);
  static final RegExp _turnOffTrailing =
      RegExp(r"^(?:hey jarvis[,.]?\s*)?turn (?:the |my )?(.+?) off[.!?]?$", caseSensitive: false);

  static final RegExp _setLevel = RegExp(
    r"^(?:hey jarvis[,.]?\s*)?set (?:the |my )?(.+?) to (\d{1,3})%?[.!?]?$",
    caseSensitive: false,
  );

  static bool looksLikeScanRequest(String text) => _scanPattern.hasMatch(text.trim());

  static bool looksLikeListDevicesRequest(String text) => _listPattern.hasMatch(text.trim());

  static bool looksLikeFullControlToggle(String text) => _fullControlPattern.hasMatch(text.trim());

  /// (deviceQuery, turnOn) for "turn on/off X" / "turn X on/off", or null.
  static (String, bool)? extractToggleCommand(String text) {
    final trimmed = text.trim();
    final on = _turnOnLeading.firstMatch(trimmed) ?? _turnOnTrailing.firstMatch(trimmed);
    if (on != null) return (on.group(1)!.trim(), true);
    final off = _turnOffLeading.firstMatch(trimmed) ?? _turnOffTrailing.firstMatch(trimmed);
    if (off != null) return (off.group(1)!.trim(), false);
    return null;
  }

  /// (deviceQuery, value 0-100) for "set X to Y[%]", or null.
  static (String, int)? extractLevelCommand(String text) {
    final match = _setLevel.firstMatch(text.trim());
    if (match == null) return null;
    final value = int.tryParse(match.group(2)!);
    if (value == null) return null;
    return (match.group(1)!.trim(), value);
  }
}
