import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

class CraveLabAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String subtitle;
  final List<Widget>? actions;

  const CraveLabAppBar({
    super.key,
    this.subtitle = 'Campus Café',
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.espresso,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      title: Row(
        children: [
          RichText(
            text: const TextSpan(
              style: TextStyle(
                fontFamily: 'Georgia',
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w700,
                fontSize: 22,
                letterSpacing: -0.3,
              ),
              children: [
                TextSpan(
                  text: 'Crave',
                  style: TextStyle(color: Colors.white),
                ),
                TextSpan(
                  text: 'Lab',
                  style: TextStyle(color: AppColors.caramel),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFD6D3D1),
              ),
            ),
          ),
        ],
      ),
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
