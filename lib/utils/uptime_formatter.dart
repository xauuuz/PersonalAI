/// Formats a [Duration] into a human-readable uptime string.
///
/// Examples:
///   - 2 hours 15 minutes -> "2h 15m"
///   - 45 minutes         -> "45m"
///   - 3 hours            -> "3h"
///   - 0 minutes          -> "0m"
String formatUptime(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);

  if (hours == 0 && minutes == 0) {
    return '0m';
  }

  final parts = <String>[];
  if (hours > 0) {
    parts.add('${hours}h');
  }
  if (minutes > 0) {
    parts.add('${minutes}m');
  }
  return parts.join(' ');
}
