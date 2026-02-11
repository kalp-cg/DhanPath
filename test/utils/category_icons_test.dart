import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/utils/category_icons.dart';

void main() {
  group('CategoryIcons', () {
    test('icons map contains main categories', () {
      expect(CategoryIcons.icons.containsKey('Food & Dining'), true);
      expect(CategoryIcons.icons.containsKey('Transportation'), true);
      expect(CategoryIcons.icons.containsKey('Shopping'), true);
      expect(CategoryIcons.icons.containsKey('Entertainment'), true);
      expect(CategoryIcons.icons.containsKey('Utilities'), true);
      expect(CategoryIcons.icons.containsKey('Healthcare'), true);
      expect(CategoryIcons.icons.containsKey('Education'), true);
    });

    test('icons map contains student-specific categories', () {
      expect(CategoryIcons.icons.containsKey('Tuition'), true);
      expect(CategoryIcons.icons.containsKey('Books & Stationery'), true);
      expect(CategoryIcons.icons.containsKey('Hostel & Rent'), true);
      expect(CategoryIcons.icons.containsKey('Mess & Canteen'), true);
      expect(CategoryIcons.icons.containsKey('College Transport'), true);
      expect(CategoryIcons.icons.containsKey('Printing & Copies'), true);
      expect(CategoryIcons.icons.containsKey('Online Courses'), true);
      expect(CategoryIcons.icons.containsKey('Exam Fees'), true);
      expect(CategoryIcons.icons.containsKey('Lab & Project'), true);
      expect(CategoryIcons.icons.containsKey('Mobile & Internet'), true);
      expect(CategoryIcons.icons.containsKey('Laundry'), true);
      expect(CategoryIcons.icons.containsKey('Personal Care'), true);
      expect(CategoryIcons.icons.containsKey('Hangout & Cafe'), true);
      expect(CategoryIcons.icons.containsKey('Gifts & Social'), true);
      expect(CategoryIcons.icons.containsKey('Emergency'), true);
      expect(CategoryIcons.icons.containsKey('Groceries'), true);
      expect(CategoryIcons.icons.containsKey('Medicines'), true);
    });

    test('getIcon returns correct icon for known category', () {
      expect(CategoryIcons.getIcon('Food & Dining'), '🍔');
      expect(CategoryIcons.getIcon('Tuition'), '🎓');
      expect(CategoryIcons.getIcon('Books & Stationery'), '📖');
      expect(CategoryIcons.getIcon('Hostel & Rent'), '🏠');
      expect(CategoryIcons.getIcon('Mess & Canteen'), '🍽️');
      expect(CategoryIcons.getIcon('College Transport'), '🚌');
      expect(CategoryIcons.getIcon('Online Courses'), '💻');
      expect(CategoryIcons.getIcon('Emergency'), '🚨');
    });

    test('getIcon returns fallback for unknown category', () {
      expect(CategoryIcons.getIcon('NonExistentCategory'), '📦');
      expect(CategoryIcons.getIcon(''), '📦');
      expect(CategoryIcons.getIcon('random'), '📦');
    });

    test('studentCategories list is not empty', () {
      expect(CategoryIcons.studentCategories.isNotEmpty, true);
      expect(CategoryIcons.studentCategories.length, greaterThanOrEqualTo(15));
    });

    test('all student categories have corresponding icons', () {
      for (final cat in CategoryIcons.studentCategories) {
        expect(
          CategoryIcons.icons.containsKey(cat),
          true,
          reason: 'Category "$cat" has no icon mapping',
        );
      }
    });

    test('generalCategories list is not empty', () {
      expect(CategoryIcons.generalCategories.isNotEmpty, true);
    });

    test('getAllCategories returns complete map', () {
      final all = CategoryIcons.getAllCategories();
      expect(all.length, CategoryIcons.icons.length);
      expect(all.containsKey('Food & Dining'), true);
      expect(all.containsKey('Tuition'), true);
    });

    test('getStudentCategories returns correct subset', () {
      final studentCats = CategoryIcons.getStudentCategories();
      expect(studentCats.length, CategoryIcons.studentCategories.length);
      for (final cat in CategoryIcons.studentCategories) {
        expect(studentCats.containsKey(cat), true);
        expect(studentCats[cat], isNotEmpty);
      }
    });

    test('student categories include essential student needs', () {
      final cats = CategoryIcons.studentCategories;
      // Core student needs
      expect(cats.contains('Food & Dining'), true);
      expect(cats.contains('Mess & Canteen'), true);
      expect(cats.contains('Books & Stationery'), true);
      expect(cats.contains('College Transport'), true);
      expect(cats.contains('Tuition'), true);
      expect(cats.contains('Hostel & Rent'), true);
      expect(cats.contains('Mobile & Internet'), true);
    });

    test('no duplicates in studentCategories', () {
      final unique = CategoryIcons.studentCategories.toSet();
      expect(unique.length, CategoryIcons.studentCategories.length);
    });

    test('no duplicates in generalCategories', () {
      final unique = CategoryIcons.generalCategories.toSet();
      expect(unique.length, CategoryIcons.generalCategories.length);
    });

    test('icons are valid emoji strings', () {
      for (final entry in CategoryIcons.icons.entries) {
        expect(
          entry.value.isNotEmpty,
          true,
          reason: 'Icon for "${entry.key}" is empty',
        );
        // All icons should be non-ASCII (emoji)
        expect(
          entry.value.runes.any((r) => r > 127),
          true,
          reason: 'Icon for "${entry.key}" is not an emoji',
        );
      }
    });
  });
}
