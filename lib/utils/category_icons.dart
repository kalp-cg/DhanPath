class CategoryIcons {
  static const Map<String, String> icons = {
    // Main Categories
    'Food & Dining': '🍔',
    'Transportation': '🚗',
    'Shopping': '🛒',
    'Entertainment': '🎬',
    'Utilities': '💡',
    'Healthcare': '🏥',
    'Education': '📚',
    'Fitness': '💪',
    'Banking': '🏦',
    'IPO': '📈',
    'IPO Application': '📈',
    'IPO Refund': '💰',

    // Student-Specific Categories
    'Tuition': '🎓',
    'Books & Stationery': '📖',
    'Hostel & Rent': '🏠',
    'Mess & Canteen': '🍽️',
    'College Transport': '🚌',
    'Printing & Copies': '🖨️',
    'Online Courses': '💻',
    'Exam Fees': '📝',
    'Lab & Project': '🔬',
    'Mobile & Internet': '📱',
    'Laundry': '👕',
    'Personal Care': '🧴',
    'Hangout & Cafe': '☕',
    'Gifts & Social': '🎁',
    'Emergency': '🚨',
    'Groceries': '🥦',
    'Medicines': '💊',

    // Transaction Types
    'Income': '💵',
    'Credit': '💳',
    'Transfer': '🔄',
    'Investment': '📊',
    'Subscription': '🔔',

    // Default
    'Uncategorized': '📦',
    'Unknown': '❓',
    'Others': '📦',
  };

  /// Student-specific categories for quick selection
  static const List<String> studentCategories = [
    'Food & Dining',
    'Mess & Canteen',
    'Books & Stationery',
    'College Transport',
    'Tuition',
    'Hostel & Rent',
    'Mobile & Internet',
    'Entertainment',
    'Hangout & Cafe',
    'Online Courses',
    'Printing & Copies',
    'Exam Fees',
    'Lab & Project',
    'Shopping',
    'Laundry',
    'Personal Care',
    'Medicines',
    'Groceries',
    'Gifts & Social',
    'Emergency',
    'Others',
  ];

  /// All general categories
  static const List<String> generalCategories = [
    'Food & Dining',
    'Transportation',
    'Shopping',
    'Entertainment',
    'Utilities',
    'Healthcare',
    'Education',
    'Fitness',
    'Banking',
    'Others',
  ];

  /// Get icon for a category, with fallback to default
  static String getIcon(String category) {
    return icons[category] ?? icons['Uncategorized']!;
  }

  /// Get all categories with their icons
  static Map<String, String> getAllCategories() {
    return Map.from(icons);
  }

  /// Get student categories with icons
  static Map<String, String> getStudentCategories() {
    return {
      for (var cat in studentCategories)
        cat: icons[cat] ?? icons['Uncategorized']!,
    };
  }
}
