import 'dart:math';

class NotificationContent {
  static final _random = Random();

  static const List<Map<String, String>> dailyReminders = [
    {
      'title': 'Any cash spends today?',
      'body': 'SMS and UPI payments are recorded automatically. Add cash expenses in a few seconds.',
    },
    {
      'title': 'Review today\'s spending',
      'body': 'Check today\'s transactions and set categories for any new payments.',
    },
    {
      'title': 'Daily check-in',
      'body': 'Add any expense that did not come through SMS or a payment app.',
    },
  ];

  static const List<Map<String, String>> weeklySummaries = [
    {
      'title': 'Your week in DhanPath',
      'body': 'See this week\'s spending by category and how it compares with your budget.',
    },
  ];

  static const List<Map<String, String>> inactivityNudges = [
    {
      'title': 'Any expenses to add?',
      'body': 'Nothing has been recorded for a few days. Add cash spends to keep your totals accurate.',
    },
  ];

  static Map<String, String> getDailyReminder() {
    return dailyReminders[_random.nextInt(dailyReminders.length)];
  }

  static Map<String, String> getWeeklySummary() {
    return weeklySummaries[_random.nextInt(weeklySummaries.length)];
  }

  static Map<String, String> getInactivityNudge() {
    return inactivityNudges[_random.nextInt(inactivityNudges.length)];
  }
}
