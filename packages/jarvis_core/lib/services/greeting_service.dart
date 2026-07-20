import 'dart:math';

class GreetingService {
  static final List<String> _greetings = [
    'At your service.',
    'Systems nominal.',
    'Ready and waiting.',
    'Standing by.',
    'All systems online.',
    'How may I assist?',
    'Awaiting your command.',
  ];

  static String randomGreeting() {
    final random = Random();
    return _greetings[random.nextInt(_greetings.length)];
  }
}
