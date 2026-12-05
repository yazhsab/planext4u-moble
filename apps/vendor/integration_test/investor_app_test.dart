import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_vendor/main.dart' as app;
import '../../customer/integration_test/investor_app_check.dart';

void main() => investorAppCheck(
  launch: app.main,
  role: 'vendor',
  authenticatedApp: () => find.byType(app.VendorApp),
);
