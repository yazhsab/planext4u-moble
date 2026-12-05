import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_customer/main.dart' as app;
import 'investor_app_check.dart';

void main() => investorAppCheck(
  launch: app.main,
  role: 'customer',
  authenticatedApp: () => find.byType(app.CustomerApp),
);
