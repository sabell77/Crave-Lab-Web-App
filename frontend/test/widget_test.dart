import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:frontend/main.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/catalog_provider.dart';
import 'package:frontend/providers/member_provider.dart';
import 'package:frontend/services/member_service.dart';

void main() {
  testWidgets('CraveLab app builds successfully', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => CatalogProvider()),
          ChangeNotifierProvider<MemberProvider>(
            create: (_) => MemberProvider(HttpMemberService()),
          ),
        ],
        child: const CraveLabApp(),
      ),
    );

    expect(find.byType(CraveLabApp), findsOneWidget);
  });
}