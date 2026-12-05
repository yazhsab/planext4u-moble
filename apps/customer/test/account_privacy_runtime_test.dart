import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_customer/main.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import '../../../packages/identity/test/account_privacy_session_test.dart'
    as identity_fixture;
import '../../../packages/identity/test/identity_session_test.dart'
    as session_fixture;
import '../../../packages/experience/test/account_exports_test.dart'
    as export_fixture;
import '../../../packages/experience/test/role_privacy_runtime_test.dart'
    as runtime_fixture;

void main() {
  for (final emptyMetadata in [false, true]) {
    testWidgets(
      'customer unsupported role metadata opens only privacy without storefront restoration',
      (tester) async {
        final now = DateTime.now().toUtc();
        final auth = identity_fixture.credential(
          now,
          roles: emptyMetadata ? const {} : const {AppRole.vendor},
          originalRoles: const ['VENDOR'],
        );
        final store = MemorySecureSessionStore();
        await store.write(auth);
        final session = IdentitySessionController(
          remote: session_fixture.FakeRemote(auth),
          store: store,
          applicationRole: AppRole.customer,
          deviceId: 'synthetic-device',
          country: 'IN',
          retainAccountPrivacySessions: true,
          clock: () => now,
        );
        var constructions = 0;
        bool Function()? active;
        final exports = export_fixture.Fixture();
        await tester.pumpWidget(
          CustomerRuntime(
            config: AppConfig.parse(
              rawEnvironment: 'development',
              rawApiBaseUrl: 'http://localhost:8080',
            ),
            identitySession: session,
            appearancePreferences: AppearancePreferencesController(
              runtime_fixture.Preferences(),
            ),
            accountPrivacyFactory:
                ({
                  required client,
                  required tenantId,
                  required country,
                  required identityId,
                  required isScopeActive,
                }) {
                  constructions++;
                  active = isScopeActive;
                  return AccountPrivacyController(
                    export_fixture.SummaryRemote(),
                    exports: exports.controller(),
                  );
                },
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AccountPrivacyScreen), findsOneWidget);
        expect(find.byType(CustomerApp), findsNothing);
        expect(constructions, 1);
        expect(active!(), isTrue);
        expect(
          tester
              .widget<AccountPrivacyScreen>(find.byType(AccountPrivacyScreen))
              .privacyOnly,
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('open-data-export-jobs')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('account-privacy-sign-out')),
        );
        await tester.pumpAndSettle();
        expect(active!(), isFalse);
        expect(session.hasAccountPrivacySession, isFalse);
        expect(find.byType(AccountPrivacyScreen), findsNothing);
        expect(find.byType(CustomerApp), findsNothing);
        expect(exports.saver.closes, 1);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
