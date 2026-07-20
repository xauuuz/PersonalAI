/// Client-side heuristic gate: flags outgoing commands that look like they
/// would spend money or create standing accounts, so the user can approve
/// or deny before Jarvis executes them.
class ApprovalService {
  static const List<String> _moneyKeywords = [
    'charge',
    'stripe',
    'invoice',
    'pay ',
    'payment',
    'purchase',
    'buy ',
    'subscribe',
    'subscription',
    'billing',
    'refund',
    'checkout',
    'credit card',
    'transfer money',
    'wire ',
  ];

  static const List<String> _paidApiKeywords = [
    'paid api',
    'api key',
    'openai',
    'anthropic',
    'twilio',
    'sendgrid',
    'upgrade plan',
    'paid tier',
  ];

  static const List<String> _accountKeywords = [
    'create account',
    'create an account',
    'sign up',
    'signup',
    'register account',
    'new account',
    'create a new user',
  ];

  /// Returns a human-readable reason if [message] should be gated behind an
  /// approval prompt, or null if it looks safe to send directly.
  static String? classify(String message) {
    final lower = message.toLowerCase();

    for (final kw in _moneyKeywords) {
      if (lower.contains(kw)) return 'Looks like it may charge money ("$kw")';
    }
    for (final kw in _paidApiKeywords) {
      if (lower.contains(kw)) return 'Looks like it may call a paid API ("$kw")';
    }
    for (final kw in _accountKeywords) {
      if (lower.contains(kw)) return 'Looks like it may create an account ("$kw")';
    }
    return null;
  }
}
