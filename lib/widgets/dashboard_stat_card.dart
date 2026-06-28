import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class DashboardStatCard extends StatelessWidget {
  const DashboardStatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.isAlert = false,
    this.accentColor,
    this.accentBackground,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool isAlert;
  final Color? accentColor;
  final Color? accentBackground;

  @override
  Widget build(BuildContext context) {
    final color =
        accentColor ?? (isAlert ? AppColors.red : AppColors.primary);
    final iconBackground = accentBackground ?? AppColors.muted;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: AppTheme.softIconDecoration(color: iconBackground),
            child: Icon(icon, size: 19, color: color),
          ),
          const Spacer(),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.foreground,
              fontSize: 23,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
