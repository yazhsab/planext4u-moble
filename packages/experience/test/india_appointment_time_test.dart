import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  for (final locale in Planext4uLocalizations.supportedLocales) {
    for (final use24Hour in [false, true]) {
      testWidgets(
        'India appointment date and clock ${locale.languageCode} 24h=$use24Hour',
        (tester) async {
          final start = DateTime.parse('2026-12-31T18:45:00Z');
          final end = DateTime.parse('2026-12-31T19:45:00Z');
          final unchanged = start.toIso8601String();
          late MaterialLocalizations labels;
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: Planext4uLocalizations.supportedLocales,
              localizationsDelegates:
                  Planext4uLocalizations.localizationsDelegates,
              home: MediaQuery(
                data: MediaQueryData(alwaysUse24HourFormat: use24Hour),
                child: Builder(
                  builder: (context) {
                    labels = MaterialLocalizations.of(context);
                    return Text(formatIndiaAppointment(context, start, end));
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final from = labels.formatTimeOfDay(
            const TimeOfDay(hour: 0, minute: 15),
            alwaysUse24HourFormat: use24Hour,
          );
          final to = labels.formatTimeOfDay(
            const TimeOfDay(hour: 1, minute: 15),
            alwaysUse24HourFormat: use24Hour,
          );
          expect(
            find.text(
              '${labels.formatShortDate(DateTime(2027, 1, 1))} • $from–$to IST',
            ),
            findsOneWidget,
          );
          expect(start.toIso8601String(), unchanged);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('an India appointment crossing midnight shows both dates', (
    tester,
  ) async {
    late MaterialLocalizations labels;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(alwaysUse24HourFormat: true),
          child: Builder(
            builder: (context) {
              labels = MaterialLocalizations.of(context);
              return Text(
                formatIndiaAppointment(
                  context,
                  DateTime.parse('2026-11-07T18:00:00Z'),
                  DateTime.parse('2026-11-07T19:00:00Z'),
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(
      find.text(
        '${labels.formatShortDate(DateTime(2026, 11, 7))} • 23:30–'
        '${labels.formatShortDate(DateTime(2026, 11, 8))} • 00:30 IST',
      ),
      findsOneWidget,
    );
  });

  testWidgets('offset-equivalent timeline instants display the same IST time', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(alwaysUse24HourFormat: true),
          child: Builder(
            builder: (context) => Column(
              children: [
                for (final instant in [
                  '2026-11-07T18:45:00Z',
                  '2026-11-08T00:15:00+05:30',
                  '2026-11-07T10:45:00-08:00',
                ])
                  Text(formatIndiaTime(context, DateTime.parse(instant))),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('00:15 IST'), findsNWidgets(3));
  });
}
