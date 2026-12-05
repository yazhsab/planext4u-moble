import 'package:flutter/widgets.dart';

/// Customer-native optional placements. Shared vendor/rider code never imports
/// an advertising SDK, and no placement is part of a purchase or reward action.
enum CustomerAdvertisingPlacement {
  home('HOME_BANNER'),
  socialFeed('SOCIAL_FEED_BANNER'),
  classifieds('CLASSIFIEDS_BANNER'),
  catalog('CATALOG_BANNER'),
  serviceDirectory('SERVICE_DIRECTORY_BANNER');

  const CustomerAdvertisingPlacement(this.wireValue);
  final String wireValue;
}

typedef CustomerAdvertisementBuilder =
    Widget Function(
      BuildContext context,
      CustomerAdvertisingPlacement placement,
    );
