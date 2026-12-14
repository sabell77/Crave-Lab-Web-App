import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../providers/auth_provider.dart';

class CraveLabAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String subtitle;
  final List<Widget>? actions;
  final bool showLogout;
  final VoidCallback? onLogout;

  const CraveLabAppBar({
    super.key,
    this.subtitle = 'Campus Café',
    this.actions,
    this.showLogout = true,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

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
      actions: [
        ...?actions,
        if (showLogout && auth.isAuthenticated)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: auth.isLoading
                  ? null
                  : () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Log Out'),
                    content: const Text(
                      'Are you sure you want to log out of CraveLab?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.terracotta,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Log Out'),
                      ),
                    ],
                  ),
                );

                if (confirm == true && context.mounted) {
                  if (onLogout != null) {
                    onLogout!();
                    return;
                  }

                  final authReader = context.read<AuthProvider>();
                  final success = await authReader.logout();

                  if (!context.mounted) return;
                  if (success) {
                    Navigator.of(context).pushNamedAndRemoveUntil(
                      '/login',
                          (route) => false,
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          authReader.errorMessage ?? 'Logout failed.',
                        ),
                        backgroundColor: AppColors.terracotta,
                      ),
                    );
                  }
                }
              },
              icon: const Icon(
                Icons.logout_rounded,
                size: 18,
                color: AppColors.oat,
              ),
              label: const Text(
                'Logout',
                style: TextStyle(
                  color: AppColors.oat,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}