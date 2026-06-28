import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/task_provider.dart';
import '../services/premium_service.dart';
import '../theme/app_theme.dart';

class PremiumUpgradeCard extends StatelessWidget {
  const PremiumUpgradeCard({super.key, required this.onOpenPremium});

  final VoidCallback onOpenPremium;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: AppTheme.softIconDecoration(
                  color: AppColors.primarySoft,
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.primary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Upgrade ke Premium',
                  style: AppTheme.sectionTitleStyle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _PremiumFeatureRow(label: 'Analisa AI Tanpa Batas'),
          const _PremiumFeatureRow(label: 'Add Sound'),
          const _PremiumFeatureRow(label: 'Text To Speech'),
          const SizedBox(height: 12),
          const Text(
            'Rp20.000 (Lifetime)',
            style: TextStyle(
              color: AppColors.foreground,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onOpenPremium,
              child: const Text('Buka Premium'),
            ),
          ),
        ],
      ),
    );
  }
}

class PremiumPreview extends StatelessWidget {
  const PremiumPreview({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: IgnorePointer(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: child,
        ),
      ),
    );
  }
}

Future<void> showPremiumPurchaseFlow(BuildContext context) async {
  final provider = context.read<TaskProvider>();

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) {
      return const AlertDialog(
        content: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            SizedBox(width: 14),
            Expanded(child: Text('Memproses Pembayaran...')),
          ],
        ),
      );
    },
  );

  try {
    await Future<void>.delayed(const Duration(seconds: 2));
    await provider.activateLifetimePremium();
    if (!context.mounted) {
      return;
    }

    Navigator.of(context, rootNavigator: true).pop();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Pembayaran Berhasil'),
          content: const Text(
            'Selamat! Akun Anda kini telah menjadi Premium dan seluruh fitur eksklusif telah terbuka.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Mulai Menggunakan'),
            ),
          ],
        );
      },
    );
  } on PremiumException catch (error) {
    if (!context.mounted) {
      return;
    }

    Navigator.of(context, rootNavigator: true).pop();
    _showPremiumMessage(context, error.message);
  } catch (_) {
    if (!context.mounted) {
      return;
    }

    Navigator.of(context, rootNavigator: true).pop();
    _showPremiumMessage(
      context,
      provider.errorMessage ?? 'Pembayaran belum berhasil diproses.',
    );
  }
}

void _showPremiumMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _PremiumFeatureRow extends StatelessWidget {
  const _PremiumFeatureRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              color: AppColors.greenSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 14,
              color: AppColors.green,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.foreground,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
