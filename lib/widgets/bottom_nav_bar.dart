import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../screens/add_transaction_screen.dart';

class BottomNavBar extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const BottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const activeColor = Color(0xFF14532D); // Deep Forest Green
    const inactiveColor = Color(0xFF66605B); // Stone Gray
    const navBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);

    return Container(
      decoration: const BoxDecoration(
        color: navBg,
        border: Border(
          top: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Home
              _buildTab(
                context,
                index: 0,
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                label: 'Home',
                activeColor: activeColor,
                inactiveColor: inactiveColor,
              ),

              // 2. Activity
              _buildTab(
                context,
                index: 1,
                icon: Icons.format_list_bulleted_rounded,
                activeIcon: Icons.format_list_bulleted_rounded,
                label: 'Activity',
                activeColor: activeColor,
                inactiveColor: inactiveColor,
              ),

              // Center: Prominent Orange Square [+] Button
              Expanded(
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AddTransactionScreen(),
                        ),
                      );
                    },
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD97706), // Saffron Amber
                        border: Border.all(color: const Color(0xFFB45309), width: 1.0),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.add,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // 3. Budgets
              _buildTab(
                context,
                index: 2,
                icon: Icons.pie_chart_outline_rounded,
                activeIcon: Icons.pie_chart_rounded,
                label: 'Budgets',
                activeColor: activeColor,
                inactiveColor: inactiveColor,
              ),

              // 4. Reports
              _buildTab(
                context,
                index: 3,
                icon: Icons.bar_chart_rounded,
                activeIcon: Icons.bar_chart_rounded,
                label: 'Reports',
                activeColor: activeColor,
                inactiveColor: inactiveColor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTab(
    BuildContext context, {
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required Color activeColor,
    required Color inactiveColor,
  }) {
    final isSelected = currentIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () {
          if (!isSelected) {
            HapticFeedback.selectionClick();
            onTap(index);
          }
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Top active indicator bar
            if (isSelected)
              Positioned(
                top: 0,
                left: 12,
                right: 12,
                child: Container(
                  height: 3.0,
                  color: activeColor,
                ),
              ),

            // Icon + Label
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSelected ? activeIcon : icon,
                    size: 22,
                    color: isSelected ? activeColor : inactiveColor,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? activeColor : inactiveColor,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
