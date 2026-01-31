import 'package:flutter/material.dart';
import '../models/subscription_model.dart';

class SubscriptionCard extends StatelessWidget {
  final SubscriptionModel subscription;
  final VoidCallback? onTap;

  const SubscriptionCard({
    super.key,
    required this.subscription,
    this.onTap,
  });

  Color _getBrandColor(String name) {
    final lowerName = name.toLowerCase();
    if (lowerName.contains('netflix')) return const Color(0xFFE50914);
    if (lowerName.contains('disney')) return const Color(0xFF113CCF);
    if (lowerName.contains('spotify')) return const Color(0xFF1DB954);
    if (lowerName.contains('google')) return const Color(0xFF4285F4);
    if (lowerName.contains('cultfit')) return const Color(0xFFE91E63);
    if (lowerName.contains('icici') || lowerName.contains('bank')) return const Color(0xFFFF6B35);
    return const Color(0xFF9E9E9E);
  }

  IconData _getBrandIcon(String name) {
    final lowerName = name.toLowerCase();
    if (lowerName.contains('netflix') || lowerName.contains('disney')) {
      return Icons.movie;
    }
    if (lowerName.contains('spotify')) return Icons.music_note;
    if (lowerName.contains('google')) return Icons.cloud;
    if (lowerName.contains('cultfit')) return Icons.fitness_center;
    if (lowerName.contains('bank') || lowerName.contains('icici')) {
      return Icons.account_balance;
    }
    return Icons.subscriptions;
  }

  @override
  Widget build(BuildContext context) {
    final brandColor = _getBrandColor(subscription.name);
    final brandIcon = _getBrandIcon(subscription.name);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Brand Icon
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: brandColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  brandIcon,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              
              // Subscription Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subscription.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF212121),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          size: 12,
                          color: Colors.grey[600],
                        ),
                        const SizedBox(width: 4),
                        Text(
                          subscription.getDaysUntilDue(),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '• ${subscription.category}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              
              // Amount
              Text(
                '₹${subscription.amount.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFF44336),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
