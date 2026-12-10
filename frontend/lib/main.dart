import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/api_constants.dart';
import 'core/constants/app_colors.dart';
import 'core/services/api_service.dart';
import 'providers/member_provider.dart';
import 'screens/customer/profile_screen.dart';
import 'services/member_service.dart';
import 'widgets/cravelab_app_bar.dart';

void main() {
  runApp(
    ChangeNotifierProvider<MemberProvider>(
      create: (_) => MemberProvider(HttpMemberService()),
      child: const CraveLabApp(),
    ),
  );
}

class CraveLabApp extends StatelessWidget {
  const CraveLabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CraveLab — Campus Café & Ordering',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.oat,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.caramel,
          primary: AppColors.espresso,
          secondary: AppColors.caramel,
          surface: AppColors.cream,
        ),
        cardTheme: CardThemeData(
          color: AppColors.cream,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.sand),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.espresso,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: const StadiumBorder(),
          ),
        ),
      ),
      home: const BaselineStatusScreen(),
    );
  }
}

class BaselineStatusScreen extends StatefulWidget {
  const BaselineStatusScreen({super.key});

  @override
  State<BaselineStatusScreen> createState() => _BaselineStatusScreenState();
}

class _BaselineStatusScreenState extends State<BaselineStatusScreen> {
  String _statusMessage = 'Checking PHP & MySQL connection...';
  bool _isConnected = false;

  @override
  void initState() {
    super.initState();
    _checkBackendHealth();
  }

  Future<void> _checkBackendHealth() async {
    try {
      final res = await ApiService.get('${ApiConstants.baseUrl}/health.php');
      setState(() {
        _isConnected = res['db_connected'] == true;
        _statusMessage =
            'Connected to MySQL (${res['menu_count']} prototype items loaded)';
      });
    } catch (e) {
      setState(() {
        _isConnected = false;
        _statusMessage = 'Backend offline: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const CraveLabAppBar(subtitle: 'Baseline Ready'),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isConnected ? Icons.check_circle : Icons.error_outline,
                    size: 48,
                    color: _isConnected
                        ? AppColors.matcha
                        : AppColors.terracotta,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'CraveLab Core Architecture Ready',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _checkBackendHealth,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Re-test API Connection'),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ProfileScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.person_outline, size: 18),
                    label: const Text('Open Member Dashboard'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
