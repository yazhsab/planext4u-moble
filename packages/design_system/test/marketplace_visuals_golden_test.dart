import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

void main() {
  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('marketplace photography ${dark ? 'dark' : 'light'} $scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? Planext4uTheme.dark : Planext4uTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              appBar: AppBar(title: const Text('Your neighbourhood')),
              body: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Planext4uDiscoverySearch(onTap: () {}),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < 4; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(
                          child: Planext4uCategoryTile(
                            label: ['Shop', 'Food', 'Services', 'Homes'][i],
                            tile: i,
                            onTap: () {},
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                  Planext4uEditorialCampaign(
                    title: 'Everyday essentials, nearby.',
                    subtitle:
                        'Discover local shops and services in your neighbourhood.',
                    actionLabel: 'Explore local shops',
                    onAction: () {},
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Original category illustrations. Product imagery comes from each seller.',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => precacheImage(
            const AssetImage(
              'assets/images/marketplace_atlas_v1.png',
              package: 'planext4u_design_system',
            ),
            tester.element(find.byType(Scaffold)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile(
            'goldens/marketplace_${Platform.operatingSystem}_${dark ? 'dark' : 'light'}_${scale.toString().replaceAll('.', '_')}.png',
          ),
        );
      });
    }
  }
}
