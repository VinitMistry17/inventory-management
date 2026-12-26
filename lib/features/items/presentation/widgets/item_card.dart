import 'package:flutter/material.dart';
import '../../utils/expiry_status.dart';

class ItemCard extends StatelessWidget {
  final String name;
  final String categoryName;
  final bool hasExpiry;
  final String? expiryDate;
  final bool isOfflineCopy;
  final VoidCallback onTap;

  const ItemCard({
    super.key,
    required this.name,
    required this.categoryName,
    required this.hasExpiry,
    this.expiryDate,
    this.isOfflineCopy = false,
    required this.onTap,
  });

  Color _badgeColor(ExpiryStatus status, ColorScheme colorScheme) {
    switch (status) {
      case ExpiryStatus.expired:
        return colorScheme.error;
      case ExpiryStatus.warning:
        return const Color(0xFFF59E0B);
      case ExpiryStatus.ok:
        return colorScheme.primary;
      case ExpiryStatus.none:
        return colorScheme.outlineVariant;
    }
  }

  String _badgeText(ExpiryStatus status, String? expiryDate) {
    if (status == ExpiryStatus.none) return "No expiry";
    final expiry = DateTime.parse(expiryDate!);
    final daysLeft = expiry.difference(DateTime.now()).inDays;
    if (status == ExpiryStatus.expired) return "Expired";
    return "$daysLeft days left";
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final status = getExpiryStatus(hasExpiry, expiryDate);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      categoryName,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    _SyncStatus(isOfflineCopy: isOfflineCopy),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _badgeColor(
                    status,
                    colorScheme,
                  ).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _badgeText(status, expiryDate),
                  style: TextStyle(
                    color: _badgeColor(status, colorScheme),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncStatus extends StatelessWidget {
  final bool isOfflineCopy;

  const _SyncStatus({required this.isOfflineCopy});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isOfflineCopy
        ? colors.onSurfaceVariant
        : const Color(0xFF16834A);
    final background = isOfflineCopy
        ? colors.surfaceContainerHighest
        : const Color(0xFF16834A).withValues(alpha: 0.10);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOfflineCopy
                ? Icons.cloud_off_outlined
                : Icons.cloud_done_outlined,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            isOfflineCopy ? 'Offline copy' : 'Up to date',
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
