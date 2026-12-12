import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

class FourDigitCodeBox extends StatelessWidget {
  const FourDigitCodeBox({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Handover code ${code.split('').join(' ')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.pinAmberBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.caramel, width: 2),
        ),
        child: Column(
          children: [
            const Text('Show this code when you collect your order'),
            const SizedBox(height: 12),
            FittedBox(
              child: Row(
                children: [
                  for (final digit in code.split(''))
                    Container(
                      width: 60,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        digit,
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          color: AppColors.espresso,
                        ),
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
