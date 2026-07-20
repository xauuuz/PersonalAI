/// A simple placeholder heuristic for estimating the "wittiness" of a text.
///
/// This is intentionally naive and will be replaced with a more sophisticated
/// model later. For now, it uses text length as a proxy:
/// - Very short texts (<= 10 chars) score 0-20.
/// - Short texts (11-30 chars) score 21-50.
/// - Medium texts (31-80 chars) score 51-80.
/// - Long texts (> 80 chars) score 81-100.
int wittinessScore(String text) {
  final length = text.trim().length;
  if (length <= 10) {
    // Very short: 0-20
    return (length * 2).clamp(0, 20);
  } else if (length <= 30) {
    // Short: 21-50
    return 20 + ((length - 10) * 1.5).round().clamp(0, 30);
  } else if (length <= 80) {
    // Medium: 51-80
    return 50 + ((length - 30) * 0.6).round().clamp(0, 30);
  } else {
    // Long: 81-100
    return (80 + ((length - 80) * 0.2).round()).clamp(81, 100);
  }
}
