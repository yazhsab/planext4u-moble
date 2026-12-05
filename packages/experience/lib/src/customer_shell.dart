import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import 'account_privacy.dart';
import 'account_privacy_screen.dart';
import 'registration_rewards_screen.dart';
import 'appearance_preferences.dart';
import 'appearance_preferences_screen.dart';
import 'bootstrap.dart';
import 'catalog.dart';
import 'catalog_location_widgets.dart';
import 'customer_advertising.dart';
import 'commerce.dart';
import 'food.dart';
import 'food_screens.dart';
import 'franchise_bank_screen.dart';
import 'identity_profile.dart';
import 'identity_profile_screen.dart';
import 'localization.dart';
import 'marketplace.dart';
import 'marketplace_screen.dart';
import 'notification_preferences.dart';
import 'notification_preferences_screen.dart';
import 'phase5.dart';
import 'phase5_screens.dart';
import 'service_booking.dart';
import 'service_booking_screens.dart';
import 'session_management_screen.dart';
import 'social.dart';
import 'social_recipients.dart';
import 'social_creator_screens.dart';
import 'social_screens.dart';
import 'storefront_cards.dart';
import 'support.dart';
import 'support_screen.dart';
import 'transaction_screens.dart';
import 'transactions.dart';

enum CustomerDestination {
  home,
  food,
  explore,
  activity,
  profile,
  socio,
  services,
}

const _customerTabs = [
  CustomerDestination.home,
  CustomerDestination.explore,
  CustomerDestination.socio,
  CustomerDestination.services,
  CustomerDestination.profile,
];

sealed class CustomerDeepLink {
  const CustomerDeepLink();

  static CustomerDeepLink? parse(Uri uri) {
    final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (segments.isEmpty || segments.first != 'app') return null;
    if (segments.length == 1 ||
        (segments.length == 2 && segments[1] == 'home')) {
      return const CustomerHomeLink();
    }
    if (segments.length == 2 && segments[1] == 'catalog') {
      return const CustomerCatalogLink();
    }
    if (segments.length == 4 &&
        segments[1] == 'catalog' &&
        segments[2] == 'items') {
      final id = Uri.decodeComponent(segments[3]);
      if (_safeIdentifier(id)) return CustomerItemLink(id);
    }
    if (segments.length == 3 && segments[1] == 'orders') {
      final id = Uri.decodeComponent(segments[2]);
      if (_safeIdentifier(id)) return CustomerOrderLink(id);
    }
    if (segments.length == 2 && segments[1] == 'social') {
      return const CustomerSocialLink();
    }
    if (segments.length == 2 &&
        const {
          'community',
          'homes',
          'classifieds',
          'emergency',
        }.contains(segments[1])) {
      return CustomerCommunityLink(switch (segments[1]) {
        'homes' => 1,
        'classifieds' => 2,
        'emergency' => 3,
        _ => 0,
      });
    }
    if (segments.length == 4 &&
        segments[1] == 'social' &&
        segments[2] == 'posts') {
      final id = Uri.decodeComponent(segments[3]);
      if (_safeIdentifier(id)) return CustomerSocialLink(postId: id);
    }
    return null;
  }
}

final class CustomerHomeLink extends CustomerDeepLink {
  const CustomerHomeLink();
}

final class CustomerCatalogLink extends CustomerDeepLink {
  const CustomerCatalogLink();
}

final class CustomerItemLink extends CustomerDeepLink {
  const CustomerItemLink(this.itemId);
  final String itemId;
}

final class CustomerOrderLink extends CustomerDeepLink {
  const CustomerOrderLink(this.orderId);
  final String orderId;
}

final class CustomerSocialLink extends CustomerDeepLink {
  const CustomerSocialLink({this.postId});
  final String? postId;
}

final class CustomerCommunityLink extends CustomerDeepLink {
  const CustomerCommunityLink(this.tab);
  final int tab;
}

bool _safeIdentifier(String value) =>
    value.isNotEmpty &&
    value.length <= 128 &&
    RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(value);

const _fallbackTrustBenefits = [
  HomeSectionItemConfig(
    id: 'best-offers',
    title: 'Best offers',
    subtitle: 'On trusted local brands',
    icon: 'offers',
  ),
  HomeSectionItemConfig(
    id: 'secure-shopping',
    title: 'Secure shopping',
    subtitle: 'Protected payments and privacy',
    icon: 'secure',
  ),
  HomeSectionItemConfig(
    id: 'fast-delivery',
    title: 'Fast delivery',
    subtitle: 'Live fulfilment updates',
    icon: 'delivery',
  ),
  HomeSectionItemConfig(
    id: 'easy-support',
    title: 'Easy support',
    subtitle: 'Help throughout your order',
    icon: 'support',
  ),
];

const _fallbackCustomerHomeSections = [
  HomeSectionConfig(
    id: 'fallback-categories',
    kind: 'CATEGORY_GRID',
    titleKey: 'home.categories',
    enabled: true,
    priority: 10,
  ),
  HomeSectionConfig(
    id: 'fallback-featured',
    kind: 'FEATURED_ITEMS',
    titleKey: 'home.featured',
    enabled: true,
    priority: 20,
  ),
];

final class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({
    required this.controller,
    this.initialDestination = CustomerDestination.home,
    this.initialItemId,
    this.marketplaceController,
    this.cartController,
    this.transactionController,
    this.serviceBookingController,
    this.foodController,
    this.socialController,
    this.phase5Controller,
    this.communityMediaCoordinator,
    this.socialRtcProviderFactory,
    this.accountPrivacyController,
    this.identityProfileController,
    this.sessionManagementController,
    this.notificationPreferencesController,
    this.supportController,
    this.appearancePreferencesController,
    this.openCommunityInitially = false,
    this.initialCommunityTab = 0,
    this.openSocialInitially = false,
    this.initialSocialPostId,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    this.onItemSelected,
    this.profileDisplayName,
    this.onSignOut,
    this.homeSections = const [],
    this.deliveryArea,
    this.onChangeLocation,
    this.onPrivacyChoices,
    this.advertisementBuilder,
    super.key,
  });

  final CustomerAdvertisementBuilder? advertisementBuilder;
  final CatalogController controller;
  final String? deliveryArea;
  final VoidCallback? onChangeLocation;
  final VoidCallback? onPrivacyChoices;
  final CustomerDestination initialDestination;
  final String? initialItemId;
  final MarketplaceController? marketplaceController;
  final CartController? cartController;
  final TransactionController? transactionController;
  final ServiceBookingController? serviceBookingController;
  final FoodController? foodController;
  final SocialController? socialController;
  final Phase5Controller? phase5Controller;
  final CommunityMediaCoordinator? communityMediaCoordinator;
  final SocialRtcOfferProviderFactory? socialRtcProviderFactory;
  final AccountPrivacyController? accountPrivacyController;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final bool openCommunityInitially;
  final int initialCommunityTab;
  final bool openSocialInitially;
  final String? initialSocialPostId;
  final PaymentProviderLauncher paymentLauncher;
  final ValueChanged<CatalogItem>? onItemSelected;
  final String? profileDisplayName;
  final Future<void> Function()? onSignOut;
  final List<HomeSectionConfig> homeSections;

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late CustomerDestination _destination = widget.initialDestination;
  int _paymentEpoch = 0;
  bool _retryingRecoveredPayment = false;
  bool _focusExploreSearch = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.transactionController?.addListener(_changed);
    widget.identityProfileController?.addListener(_changed);
    widget.transactionController?.recoverPayment();
    if (widget.controller.state.home == null) widget.controller.loadHome();
    if (widget.initialItemId != null &&
        widget.marketplaceController != null &&
        widget.cartController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openProduct(widget.initialItemId!);
      });
    }
    if (widget.openSocialInitially && widget.socialController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSocial(postId: widget.initialSocialPostId);
      });
    }
    if (widget.openCommunityInitially && widget.phase5Controller != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openCommunity(widget.initialCommunityTab);
      });
    }
  }

  @override
  void didUpdateWidget(CustomerHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller) ||
        !identical(
          oldWidget.transactionController,
          widget.transactionController,
        ) ||
        !identical(
          oldWidget.serviceBookingController,
          widget.serviceBookingController,
        ) ||
        !identical(oldWidget.paymentLauncher, widget.paymentLauncher)) {
      ++_paymentEpoch;
      _retryingRecoveredPayment = false;
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (oldWidget.transactionController != widget.transactionController) {
      oldWidget.transactionController?.removeListener(_changed);
      widget.transactionController?.addListener(_changed);
      widget.transactionController?.recoverPayment();
    }
    if (oldWidget.identityProfileController !=
        widget.identityProfileController) {
      oldWidget.identityProfileController?.removeListener(_changed);
      widget.identityProfileController?.addListener(_changed);
    }
  }

  @override
  void dispose() {
    ++_paymentEpoch;
    widget.controller.removeListener(_changed);
    widget.transactionController?.removeListener(_changed);
    widget.identityProfileController?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final transaction = widget.transactionController;
    final payment = transaction?.state.payment;
    final onHome = _destination == CustomerDestination.home;
    final hasOwnHeader =
        (_destination == CustomerDestination.socio &&
            (widget.socialController != null ||
                widget.phase5Controller != null)) ||
        (_destination == CustomerDestination.services &&
            _servicePostalCode != null);
    final showSearch = onHome && widget.marketplaceController != null;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final showWrappedHeader = textScale >= 1.25 || viewportWidth < 360;
    final searchHeight = showWrappedHeader ? 32 + 42 * textScale : 64.0;
    final showLocation =
        onHome &&
        (widget.onChangeLocation != null ||
            widget.deliveryArea?.isNotEmpty == true);
    final useRail = viewportWidth >= 840;
    final selectedIndex = _customerTabs.indexOf(switch (_destination) {
      CustomerDestination.food => CustomerDestination.home,
      CustomerDestination.activity => CustomerDestination.profile,
      _ => _destination,
    });
    void select(int index) => _selectBottomDestination(_customerTabs[index]);
    final destinations = <NavigationDestination>[
      NavigationDestination(
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home),
        label: strings.homeTitle,
      ),
      NavigationDestination(
        icon: const Icon(Icons.shopping_bag_outlined),
        selectedIcon: const Icon(Icons.shopping_bag_rounded),
        label: strings.shopTitle,
      ),
      NavigationDestination(
        icon: const Icon(Icons.people_alt_outlined),
        selectedIcon: const Icon(Icons.people_alt),
        label: strings.socioTitle,
      ),
      NavigationDestination(
        icon: const Icon(Icons.home_repair_service_outlined),
        selectedIcon: const Icon(Icons.home_repair_service_rounded),
        label: strings.servicesTitle,
      ),
      NavigationDestination(
        icon: const Icon(Icons.person_outline),
        selectedIcon: const Icon(Icons.person),
        label: strings.accountTitle,
      ),
    ];
    final content = Column(
      children: [
        if (_destination != CustomerDestination.socio &&
            transaction?.state.paymentConfirmationPending == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: MaterialBanner(
                backgroundColor: colors.secondaryContainer,
                dividerColor: Colors.transparent,
                leading: Icon(
                  Icons.schedule_rounded,
                  size: 20,
                  color: colors.onSecondaryContainer,
                ),
                forceActionsBelow: textScale >= 1.6,
                content: Text(
                  payment == null
                      ? transaction?.state.message ??
                            'Your previous payment request needs review. Check its status before starting another.'
                      : payment.needsReview
                      ? 'Your previous payment request needs review. Check its status before starting another.'
                      : payment.canRetryPayment
                      ? 'Your previous payment needs attention.'
                      : 'Your previous payment is still being confirmed.',
                ),
                contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
                actions: [
                  if (payment?.canRetryPayment == true)
                    TextButton(
                      onPressed: _retryingRecoveredPayment
                          ? null
                          : _retryRecoveredPayment,
                      child: const Text('Retry payment'),
                    ),
                  TextButton(
                    onPressed: _retryingRecoveredPayment
                        ? null
                        : transaction!.recoverPayment,
                    child: const Text('Check status'),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: onHome
              ? Planext4uReadingPane(maxWidth: 1040, child: _body(strings))
              : _body(strings),
        ),
      ],
    );
    return Scaffold(
      appBar: hasOwnHeader
          ? null
          : AppBar(
              toolbarHeight: showLocation
                  ? 60 * textScale.clamp(1.0, 2.5)
                  : null,
              title: showLocation
                  ? InkWell(
                      onTap: widget.onChangeLocation,
                      borderRadius: BorderRadius.circular(10),
                      child: Row(
                        children: [
                          const Planext4uIconTile(
                            Icons.location_on_rounded,
                            size: 36,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.deliveryAddress,
                                  maxLines: showWrappedHeader ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  widget.deliveryArea?.isNotEmpty == true
                                      ? widget.deliveryArea!
                                      : strings.chooseManually,
                                  maxLines: showWrappedHeader ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (widget.onChangeLocation != null)
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 19,
                            ),
                        ],
                      ),
                    )
                  : Text(switch (_destination) {
                      CustomerDestination.home => strings.homeTitle,
                      CustomerDestination.food => strings.foodTitle,
                      CustomerDestination.explore => strings.shopTitle,
                      CustomerDestination.activity => strings.activityTitle,
                      CustomerDestination.profile => strings.accountTitle,
                      CustomerDestination.socio => strings.socioTitle,
                      CustomerDestination.services => strings.servicesTitle,
                    }),
              bottom: showSearch
                  ? PreferredSize(
                      preferredSize: Size.fromHeight(searchHeight),
                      child: SizedBox(
                        height: searchHeight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Center(
                            child: Planext4uDiscoverySearch(
                              key: const ValueKey('home-search'),
                              label: strings.searchLocal,
                              inHeader: true,
                              onTap: () => _openExplore(focusSearch: true),
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
              actions: [
                if (!onHome && widget.phase5Controller != null)
                  IconButton(
                    key: const ValueKey('open-community'),
                    tooltip: 'Open Homes, Classifieds and Emergency',
                    onPressed: () => _openCommunity(0),
                    icon: const Icon(Icons.grid_view_rounded),
                  ),
                if (widget.cartController case final cart?)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ListenableBuilder(
                      listenable: cart,
                      builder: (context, _) {
                        final count = cart.state.cart?.items.length ?? 0;
                        return IconButton.filledTonal(
                          key: const ValueKey('open-customer-cart'),
                          tooltip: strings.cartTitle,
                          onPressed: _openCart,
                          icon: Badge(
                            isLabelVisible: count > 0,
                            label: Text(count > 99 ? '99+' : '$count'),
                            child: const Icon(Icons.shopping_bag_outlined),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
      body: SafeArea(
        child: useRail
            ? Row(
                children: [
                  NavigationRail(
                    scrollable: true,
                    extended: MediaQuery.sizeOf(context).width >= 1100,
                    labelType: MediaQuery.sizeOf(context).width >= 1100
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.selected,
                    selectedIndex: selectedIndex,
                    onDestinationSelected: select,
                    destinations: [
                      for (final destination in destinations)
                        NavigationRailDestination(
                          icon: destination.icon,
                          selectedIcon: destination.selectedIcon,
                          label: Text(destination.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Planext4uReadingPane(maxWidth: 1120, child: content),
                  ),
                ],
              )
            : content,
      ),
      bottomNavigationBar: useRail
          ? null
          : Planext4uNavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: select,
              destinations: destinations,
            ),
    );
  }

  void _selectBottomDestination(CustomerDestination destination) {
    if (destination == CustomerDestination.explore) {
      _openExplore();
    } else if (destination == CustomerDestination.services) {
      _selectServices();
    } else {
      setState(() => _destination = destination);
    }
  }

  void _openExplore({bool focusSearch = false}) {
    setState(() {
      _focusExploreSearch = focusSearch;
      _destination = CustomerDestination.explore;
    });
  }

  Future<void> _retryRecoveredPayment() async {
    final controller = widget.transactionController;
    final launcher = widget.paymentLauncher;
    final epoch = _paymentEpoch;
    final route = ModalRoute.of(context);
    bool foreground() => route?.isCurrent ?? true;
    bool current() =>
        mounted &&
        epoch == _paymentEpoch &&
        identical(widget.transactionController, controller) &&
        controller?.isDisposed == false &&
        identical(widget.paymentLauncher, launcher);
    if (controller == null ||
        controller.isDisposed ||
        _retryingRecoveredPayment ||
        !foreground()) {
      return;
    }
    setState(() => _retryingRecoveredPayment = true);
    try {
      final payment = await controller.retryPayment();
      if (!current() || payment == null || !foreground()) return;
      if (payment.canContinuePayment) {
        try {
          await launcher.launch(payment);
        } catch (_) {
          // Unknown payment outcomes remain in the scoped recovery store.
        }
      }
      if (!current()) return;
      await controller.recoverPayment();
    } finally {
      if (current()) setState(() => _retryingRecoveredPayment = false);
    }
  }

  Future<void> _openIdentityProfile() async {
    final controller = widget.identityProfileController;
    if (controller == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IdentityProfileScreen(controller: controller),
      ),
    );
  }

  Future<void> _openSupport() async {
    final controller = widget.supportController;
    if (controller != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SupportScreen(controller: controller),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(Planext4uSpacing.x5),
          child: Text(
            'Open an order from Activity for order-specific cancellation or return help.',
          ),
        ),
      ),
    );
  }

  Widget _body(Planext4uLocalizations strings) {
    if (_destination == CustomerDestination.socio) {
      if (widget.socialController case final social?) {
        return _socialScreen(social);
      }
      if (widget.phase5Controller case final community?) {
        return _communityScreen(community, 0);
      }
      return const Planext4uStatePanel(
        state: Planext4uViewState.empty,
        title: 'Socio is unavailable',
        message: 'Check back for updates from your community.',
      );
    }
    if (_destination == CustomerDestination.services) return _servicesTab();
    if (_destination == CustomerDestination.food &&
        widget.foodController != null) {
      return CustomerFoodScreen(
        controller: widget.foodController!,
        paymentLauncher: widget.paymentLauncher,
        deliveryPostalCode: widget.foodController!.postalCode,
        onChangeLocation: widget.onChangeLocation,
      );
    }
    if (_destination == CustomerDestination.explore &&
        widget.marketplaceController != null) {
      return MarketplaceExploreScreen(
        controller: widget.marketplaceController!,
        onItemSelected: _openProduct,
        advertisementBuilder: widget.advertisementBuilder,
        autofocusSearch: _focusExploreSearch,
      );
    }
    if (_destination == CustomerDestination.activity &&
        widget.transactionController != null) {
      return CustomerActivityScreen(
        controller: widget.transactionController!,
        paymentLauncher: widget.paymentLauncher,
        registrationRewards: widget.phase5Controller?.registrationRewards,
      );
    }
    if (_destination != CustomerDestination.home) {
      if (_destination == CustomerDestination.profile) {
        final displayName =
            widget
                .identityProfileController
                ?.state
                .current
                ?.profile
                .displayName ??
            widget.profileDisplayName;
        return Planext4uReadingPane(
          child: ListView(
            key: const ValueKey('customer-account-list'),
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              Planext4uPageLead(
                title: displayName?.trim().isNotEmpty == true
                    ? displayName!.trim()
                    : 'Planext4u customer',
                icon: Icons.person_outline_rounded,
              ),
              const SizedBox(height: Planext4uSpacing.x4),
              _CustomerAccountSection(
                title: 'Profile and delivery',
                children: [
                  if (widget.identityProfileController != null)
                    ListTile(
                      key: const ValueKey('customer-edit-identity-profile'),
                      leading: const Icon(Icons.manage_accounts_outlined),
                      title: const Text('Personal profile'),
                      subtitle: const Text(
                        'Edit your display name, language and time zone',
                      ),
                      onTap: _openIdentityProfile,
                    ),
                  ListTile(
                    leading: const Icon(Icons.location_on_outlined),
                    title: const Text('Saved addresses'),
                    subtitle: const Text(
                      'Manage serviceable delivery locations',
                    ),
                    onTap: widget.transactionController == null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => CustomerAddressesScreen(
                                controller: widget.transactionController!,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
              if (widget.transactionController != null ||
                  widget.serviceBookingController != null ||
                  widget.phase5Controller?.registrationRewards != null ||
                  widget.socialController?.socialCreatorRewards != null)
                _CustomerAccountSection(
                  title: 'Orders and rewards',
                  children: [
                    if (widget.transactionController != null) ...[
                      ListTile(
                        key: const ValueKey('open-customer-wallet'),
                        leading: const Icon(
                          Icons.account_balance_wallet_outlined,
                        ),
                        title: Text(strings.walletRewardsTitle),
                        subtitle: Text(strings.walletRewardsSummary),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (context) => Scaffold(
                              appBar: AppBar(
                                toolbarHeight: MediaQuery.textScalerOf(context)
                                    .scale(kToolbarHeight)
                                    .clamp(kToolbarHeight, double.infinity),
                                title: Text(
                                  Planext4uLocalizations.of(
                                    context,
                                  ).walletRewardsTitle,
                                ),
                              ),
                              body: CustomerActivityScreen(
                                controller: widget.transactionController!,
                                initialTab: CustomerActivityTab.wallet,
                                paymentLauncher: widget.paymentLauncher,
                                registrationRewards: widget
                                    .phase5Controller
                                    ?.registrationRewards,
                              ),
                            ),
                          ),
                        ),
                      ),
                      ListTile(
                        key: const ValueKey('open-order-activity'),
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(strings.activityTitle),
                        subtitle: const Text(
                          'Orders, tracking, returns and payment recovery',
                        ),
                        onTap: () => setState(
                          () => _destination = CustomerDestination.activity,
                        ),
                      ),
                    ],
                    if (widget.serviceBookingController != null)
                      ListTile(
                        leading: const Icon(Icons.home_repair_service_outlined),
                        title: const Text('Local service bookings'),
                        subtitle: const Text(
                          'Appointments, start code and completion evidence',
                        ),
                        onTap: _selectServices,
                      ),
                    if (widget.phase5Controller?.registrationRewards
                        case final rewards?)
                      ListTile(
                        key: const ValueKey('open-registration-rewards'),
                        leading: const Icon(Icons.card_giftcard_outlined),
                        title: const Text('Welcome & referral rewards'),
                        subtitle: const Text(
                          'Verified eligibility, points and expiry',
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                RegistrationRewardsScreen(remote: rewards),
                          ),
                        ),
                      ),
                    if (widget.socialController?.socialCreatorRewards
                        case final creator?)
                      ListTile(
                        key: const ValueKey('open-social-creator-rewards'),
                        leading: const Icon(Icons.auto_awesome_outlined),
                        title: Text(
                          strings.creatorReward(CreatorRewardText.title),
                        ),
                        subtitle: Text(
                          strings.creatorReward(
                            CreatorRewardText.entryDescription,
                          ),
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SocialCreatorRewardsScreen(remote: creator),
                          ),
                        ),
                      ),
                  ],
                ),
              _CustomerAccountSection(
                title: 'Settings and support',
                children: [
                  const FranchiseBankEntry(),
                  ListTile(
                    key: const ValueKey('customer-support'),
                    leading: const Icon(Icons.help_outline),
                    title: const Text('Help and support'),
                    subtitle: const Text(
                      'Orders, payments, returns and safety',
                    ),
                    onTap: _openSupport,
                  ),
                  if (widget.onPrivacyChoices != null)
                    ListTile(
                      key: const ValueKey('customer-consent-preferences'),
                      leading: const Icon(Icons.tune_outlined),
                      title: const Text('Privacy choices'),
                      subtitle: const Text(
                        'Account policies and optional permissions',
                      ),
                      onTap: widget.onPrivacyChoices,
                    ),
                  if (widget.accountPrivacyController != null)
                    AccountPrivacyEntry(
                      key: const ValueKey('customer-account-privacy'),
                      controller: widget.accountPrivacyController!,
                    ),
                  if (widget.sessionManagementController != null)
                    ListTile(
                      key: const ValueKey('customer-signed-in-devices'),
                      leading: const Icon(Icons.devices_outlined),
                      title: const Text('Signed-in devices'),
                      subtitle: const Text(
                        'Review account sessions and sign out another device',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => IdentitySessionManagementScreen(
                            controller: widget.sessionManagementController!,
                          ),
                        ),
                      ),
                    ),
                  if (widget.notificationPreferencesController != null)
                    ListTile(
                      key: const ValueKey('customer-notification-preferences'),
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Notification preferences'),
                      subtitle: const Text(
                        'Choose channels for orders, security and offers',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotificationPreferencesScreen(
                            controller:
                                widget.notificationPreferencesController!,
                          ),
                        ),
                      ),
                    ),
                  if (widget.appearancePreferencesController != null)
                    ListTile(
                      key: const ValueKey('customer-appearance-preferences'),
                      leading: const Icon(Icons.contrast_outlined),
                      title: const Text('Appearance and accessibility'),
                      subtitle: const Text(
                        'Language, theme, text size, motion and data usage',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AppearancePreferencesScreen(
                            controller: widget.appearancePreferencesController!,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Planext4uSpacing.x4),
              OutlinedButton.icon(
                onPressed: widget.onSignOut == null
                    ? null
                    : () async => widget.onSignOut!(),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ],
          ),
        );
      }
      return Planext4uStatePanel(
        state: Planext4uViewState.empty,
        title:
            '${_destination.name[0].toUpperCase()}${_destination.name.substring(1)}',
        message:
            'This destination is enabled as its Phase 2 contract becomes available.',
      );
    }
    final state = widget.controller.state;
    final locations = widget.controller.locations;
    if (state.home == null || state.status == CatalogStatus.empty) {
      return _catalogState(switch (state.status) {
        CatalogStatus.loading => const LinearProgressIndicator(
          semanticsLabel: 'Loading your neighbourhood',
        ),
        CatalogStatus.failure => Planext4uStatePanel(
          state: Planext4uViewState.error,
          title: 'Couldn’t load nearby products',
          message: 'Try again to see what’s available in your area.',
          actionLabel: strings.retry,
          onAction: widget.controller.loadHome,
        ),
        _ => Planext4uStatePanel(
          state: Planext4uViewState.empty,
          title: 'Nothing nearby yet',
          message: 'Try a different serviceable location.',
          actionLabel: strings.retry,
          onAction: widget.controller.loadHome,
        ),
      });
    }
    final home = state.home!;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    return RefreshIndicator(
      onRefresh: widget.controller.loadHome,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (locations != null &&
              (locations.scope.requiresLocation || locations.failed))
            SliverToBoxAdapter(
              child: CatalogLocationControl(controller: locations),
            ),
          if (state.status == CatalogStatus.offline ||
              home.projectionStatus != ProjectionStatus.fresh)
            SliverToBoxAdapter(
              child: MaterialBanner(
                content: Text(
                  state.status == CatalogStatus.offline
                      ? strings.offlineData
                      : home.projectionStatus == ProjectionStatus.stale
                      ? 'Some availability may be out of date.'
                      : 'Some services are temporarily unavailable.',
                ),
                actions: [
                  TextButton(
                    onPressed: widget.controller.loadHome,
                    child: Text(strings.retry),
                  ),
                ],
              ),
            ),
          SliverToBoxAdapter(child: _homeModuleLauncher()),
          ..._configuredHomeSlivers(home, strings, largeText: largeText),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  List<Widget> _configuredHomeSlivers(
    CustomerHomeProjection home,
    Planext4uLocalizations strings, {
    required bool largeText,
  }) {
    final configured = normalizeCustomerHomeSections(widget.homeSections);
    final sections = configured.isEmpty
        ? _fallbackCustomerHomeSections
        : configured;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return [
      for (final section in sections)
        if (section.kind == 'HERO')
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Planext4uSpacing.x4,
              Planext4uSpacing.x2,
              Planext4uSpacing.x4,
              Planext4uSpacing.x3,
            ),
            sliver: SliverToBoxAdapter(
              child: Card(
                key: ValueKey('home-section-${section.id}'),
                margin: EdgeInsets.zero,
                color: Theme.of(context).colorScheme.primaryContainer,
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  leading: const SizedBox.square(
                    dimension: 52,
                    child: ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(10)),
                      child: Planext4uEditorialImage(tile: 0),
                    ),
                  ),
                  title: Text(
                    _homeSectionTitle(
                      section,
                      strings,
                      fallback: 'Shop nearby',
                    ),
                  ),
                  subtitle: section.displaySubtitle.isEmpty
                      ? null
                      : Text(section.displaySubtitle),
                  trailing: section.actionRoute.isEmpty
                      ? null
                      : IconButton(
                          tooltip: section.actionLabel.isEmpty
                              ? strings.shopTitle
                              : section.actionLabel,
                          onPressed: _homeRouteAction(section.actionRoute),
                          icon: const Icon(Icons.arrow_forward_rounded),
                        ),
                ),
              ),
            ),
          )
        else if (section.kind == 'TRUST_BENEFITS')
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Planext4uSpacing.x4,
              0,
              Planext4uSpacing.x4,
              Planext4uSpacing.x4,
            ),
            sliver: SliverToBoxAdapter(
              child: Planext4uCompactBenefits(
                key: ValueKey('home-section-${section.id}'),
                items: [
                  for (final item in _homeBenefitItems(section))
                    (
                      title: item.title,
                      subtitle: item.subtitle,
                      icon: item.icon,
                      onTap: item.onTap,
                    ),
                ],
              ),
            ),
          )
        else if (section.kind == 'CATEGORY_GRID' && home.categories.isNotEmpty)
          SliverToBoxAdapter(
            child: _homeCategories(home.categories, section, strings),
          )
        else if (section.kind == 'SERVICE_RAIL' &&
            section.collectionId.isNotEmpty &&
            home.serviceCollections.containsKey(section.collectionId))
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Planext4uSpacing.x4,
              0,
              Planext4uSpacing.x4,
              Planext4uSpacing.x5,
            ),
            sliver: SliverToBoxAdapter(
              child: _serviceCollectionRail(
                section,
                home.serviceCollections[section.collectionId]!,
                strings,
                textScale: textScale,
                largeText: largeText,
              ),
            ),
          )
        else if (section.kind == 'SERVICE_DISCOVERY')
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Planext4uSpacing.x4,
              0,
              Planext4uSpacing.x4,
              Planext4uSpacing.x5,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Planext4uSectionHeader(
                    title: _homeSectionTitle(
                      section,
                      strings,
                      fallback: 'Popular services',
                    ),
                    subtitle: section.displaySubtitle.isEmpty
                        ? null
                        : section.displaySubtitle,
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  Planext4uBenefitStrip(items: _homeServiceItems(section)),
                ],
              ),
            ),
          )
        else if ((section.kind == 'FEATURED_ITEMS' ||
                section.kind == 'BESTSELLERS') &&
            home.featuredItems.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _storefrontHeading(
              _homeSectionTitle(section, strings, fallback: strings.featured),
              browseLabel: strings.shopTitle,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(
              horizontal: Planext4uSpacing.x4,
            ),
            sliver: StorefrontProductGrid(
              items: home.featuredItems,
              buildCard: _homeProductCard,
            ),
          ),
        ] else if (section.kind == 'RECOMMENDATIONS' &&
            home.recommendations.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _storefrontHeading(
              _homeSectionTitle(
                section,
                strings,
                fallback: 'Recommended for you',
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(
              horizontal: Planext4uSpacing.x4,
            ),
            sliver: StorefrontProductGrid(
              items: home.recommendations,
              buildCard: _homeProductCard,
            ),
          ),
        ] else if (section.kind == 'LEADERBOARD' && home.leaderboard.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Planext4uSpacing.x4,
                0,
                Planext4uSpacing.x4,
                Planext4uSpacing.x5,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _homeSectionTitle(
                      section,
                      strings,
                      fallback: 'Top local sellers',
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  for (var index = 0; index < home.leaderboard.length; index++)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(child: Text('${index + 1}')),
                      title: Text(home.leaderboard[index].sellerName),
                      subtitle: Text(
                        '${home.leaderboard[index].ratingAverage.toStringAsFixed(1)} ★ • '
                        '${home.leaderboard[index].reviewCount} reviews',
                      ),
                      trailing: home.leaderboard[index].verified
                          ? const Icon(
                              Icons.verified,
                              semanticLabel: 'Verified',
                            )
                          : null,
                    ),
                ],
              ),
            ),
          )
        else if (section.kind == 'HELP_SHORTCUTS' &&
            home.helpShortcuts.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Planext4uSpacing.x4,
                0,
                Planext4uSpacing.x4,
                Planext4uSpacing.x6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _homeSectionTitle(section, strings, fallback: 'Quick help'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  Wrap(
                    spacing: Planext4uSpacing.x2,
                    runSpacing: Planext4uSpacing.x2,
                    children: [
                      for (final shortcut in home.helpShortcuts)
                        ActionChip(
                          avatar: const Icon(Icons.help_outline, size: 18),
                          label: Text(shortcut.title),
                          onPressed: () => setState(
                            () =>
                                _destination = shortcut.route == '/app/catalog'
                                ? CustomerDestination.explore
                                : CustomerDestination.activity,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    ];
  }

  String _homeSectionTitle(
    HomeSectionConfig section,
    Planext4uLocalizations strings, {
    required String fallback,
  }) {
    if (section.displayTitle.isNotEmpty) return section.displayTitle;
    return strings.homeSectionTitle(section.titleKey, fallback: fallback);
  }

  List<Planext4uBenefitItem> _homeBenefitItems(HomeSectionConfig section) {
    final items = section.items.isEmpty
        ? _fallbackTrustBenefits
        : section.items;
    return List.unmodifiable([
      for (final item in items)
        Planext4uBenefitItem(
          title: item.title,
          subtitle: item.subtitle,
          icon: _homeBenefitIcon(item.icon),
          onTap: _homeRouteAction(item.actionRoute),
        ),
    ]);
  }

  List<Planext4uBenefitItem> _homeServiceItems(HomeSectionConfig section) {
    final items = section.items.isEmpty
        ? const [
            HomeSectionItemConfig(
              id: 'local-services',
              title: 'Local services',
              subtitle: 'Book trusted help near you',
              icon: 'services',
              actionRoute: '/app/services',
            ),
          ]
        : section.items;
    return List.unmodifiable([
      for (final item in items)
        Planext4uBenefitItem(
          title: item.title,
          subtitle: item.subtitle,
          icon: _homeBenefitIcon(item.icon),
          onTap: _homeRouteAction(item.actionRoute),
        ),
    ]);
  }

  Widget _catalogState(Widget child) {
    final locations = widget.controller.locations;
    return RefreshIndicator(
      onRefresh: widget.controller.loadHome,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (locations != null &&
              (locations.scope.requiresLocation || locations.failed))
            CatalogLocationControl(controller: locations),
          _homeModuleLauncher(),
          Padding(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _serviceCollectionRail(
    HomeSectionConfig section,
    CatalogServiceCollection collection,
    Planext4uLocalizations strings, {
    required double textScale,
    required bool largeText,
  }) {
    final items = collection.items.take(section.maximumItems).toList();
    final canOpen =
        widget.serviceBookingController != null &&
        widget.transactionController != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Planext4uSectionHeader(
          title: _homeSectionTitle(
            section,
            strings,
            fallback: collection.title,
          ),
          subtitle: section.displaySubtitle.isEmpty
              ? null
              : section.displaySubtitle,
          actionLabel: canOpen ? 'View all' : null,
          onAction: canOpen ? _selectServices : null,
        ),
        const SizedBox(height: Planext4uSpacing.x2),
        Planext4uHorizontalRail(
          semanticLabel: '${collection.title} service collection',
          height: textScale >= 1.8 ? 420 : (largeText ? 360 : 314),
          itemWidth: textScale >= 1.8 ? 288 : 248,
          children: [
            for (final item in items)
              _CatalogServiceCollectionCard(
                key: ValueKey('service-collection-${item.serviceId}'),
                item: item,
                onPressed: item.serviceable && canOpen ? _selectServices : null,
              ),
          ],
        ),
      ],
    );
  }

  IconData _homeBenefitIcon(String value) => switch (value) {
    'offers' => Icons.local_offer_outlined,
    'secure' => Icons.verified_user_outlined,
    'delivery' => Icons.local_shipping_outlined,
    'support' => Icons.support_agent_outlined,
    'services' => Icons.home_repair_service_outlined,
    'food' => Icons.restaurant_outlined,
    _ => Icons.info_outline,
  };

  VoidCallback? _homeRouteAction(String route) => switch (route) {
    '/app/catalog' when widget.marketplaceController != null => _openExplore,
    '/app/orders' when widget.transactionController != null => () => setState(
      () => _destination = CustomerDestination.activity,
    ),
    '/app/services'
        when widget.serviceBookingController != null &&
            widget.transactionController != null =>
      _selectServices,
    '/app/food' when widget.foodController != null => () => setState(
      () => _destination = CustomerDestination.food,
    ),
    '/app/social' when widget.socialController != null => _openSocial,
    '/app/community' when widget.phase5Controller != null =>
      () => _openCommunity(0),
    '/app/homes' when widget.phase5Controller != null => () => _openCommunity(
      1,
    ),
    '/app/classifieds' when widget.phase5Controller != null =>
      () => _openCommunity(2),
    '/app/emergency' when widget.phase5Controller != null =>
      () => _openCommunity(3),
    _ => null,
  };

  Widget _homeModuleLauncher() {
    final strings = Planext4uLocalizations.of(context);
    final modules =
        <({String key, String label, IconData icon, VoidCallback? onTap})>[
          (
            key: 'shop',
            label: strings.shopTitle,
            icon: Icons.shopping_bag_outlined,
            onTap: widget.marketplaceController == null ? null : _openExplore,
          ),
          (
            key: 'food',
            label: strings.foodTitle,
            icon: Icons.restaurant_outlined,
            onTap: widget.foodController == null
                ? null
                : () => setState(() => _destination = CustomerDestination.food),
          ),
          (
            key: 'services',
            label: strings.servicesTitle,
            icon: Icons.home_repair_service_outlined,
            onTap:
                widget.serviceBookingController == null ||
                    widget.transactionController == null
                ? null
                : _selectServices,
          ),
          (
            key: 'homes',
            label: strings.homesTitle,
            icon: Icons.home_work_outlined,
            onTap: widget.phase5Controller == null
                ? null
                : () => _openCommunity(1),
          ),
          (
            key: 'classifieds',
            label: strings.classifiedsTitle,
            icon: Icons.sell_outlined,
            onTap: widget.phase5Controller == null
                ? null
                : () => _openCommunity(2),
          ),
          (
            key: 'socio',
            label: strings.socioTitle,
            icon: Icons.people_alt_outlined,
            onTap:
                widget.socialController != null ||
                    widget.phase5Controller != null
                ? () => _selectBottomDestination(CustomerDestination.socio)
                : null,
          ),
          (
            key: 'emergency',
            label: strings.emergencyTitle,
            icon: Icons.emergency_outlined,
            onTap: widget.phase5Controller == null
                ? null
                : () => _openCommunity(3),
          ),
        ];
    final shop = modules.first;
    final emergency = modules.last;
    final shopEntry = switch (shop.onTap) {
      final openShop? => Planext4uNeighbourhoodHero(
        actionKey: const ValueKey('home-module-shop'),
        title: strings.exploreNearby,
        actionLabel: shop.label,
        onAction: openShop,
      ),
      null => Planext4uSectionHeader(title: strings.exploreNearby),
    };
    final primary = modules
        .where(
          (module) =>
              (module.key == 'food' || module.key == 'services') &&
              module.onTap != null,
        )
        .toList(growable: false);
    final shortcuts = modules
        .where(
          (module) =>
              const {'homes', 'classifieds', 'socio'}.contains(module.key) &&
              module.onTap != null,
        )
        .toList(growable: false);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          shopEntry,
          const SizedBox(height: 10),
          if (primary.isNotEmpty) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 8.0;
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final columns = constraints.maxWidth >= 274 && scale < 1.55
                    ? primary.length
                    : 1;
                final width =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final module in primary)
                      SizedBox(
                        width: width,
                        child: _CustomerPrimaryLink(
                          key: ValueKey('home-module-${module.key}'),
                          label: module.label,
                          icon: module.icon,
                          food: module.key == 'food',
                          onTap: module.onTap!,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
          ],
          if (shortcuts.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final columns = (constraints.maxWidth / (80 * scale))
                    .floor()
                    .clamp(1, shortcuts.length);
                const gap = 6.0;
                final width =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final module in shortcuts)
                      SizedBox(
                        width: width,
                        child: _CustomerQuickLink(
                          key: ValueKey('home-module-${module.key}'),
                          label: module.label,
                          icon: module.icon,
                          onTap: module.onTap!,
                          background: colors.surfaceContainerLow,
                          foreground: colors.primary,
                        ),
                      ),
                  ],
                );
              },
            ),
          if (emergency.onTap case final openEmergency?) ...[
            const SizedBox(height: 8),
            Material(
              color: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Planext4uRadii.control),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                key: const ValueKey('home-module-emergency'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Planext4uIconTile(
                  emergency.icon,
                  size: 34,
                  background: colors.errorContainer,
                  foreground: colors.onErrorContainer,
                ),
                title: Text(emergency.label),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: openEmergency,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _homeProductCard(CatalogItem item) => StorefrontProductCard(
    item: item,
    onAdd: _homeCartVariant(item) == null
        ? null
        : () => _addHomeItemToCart(item),
    onOpen: () {
      if (widget.onItemSelected case final selected?) {
        selected(item);
      } else {
        _openProduct(item.id);
      }
    },
  );

  Widget _storefrontHeading(String title, {String? browseLabel}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (browseLabel != null && widget.marketplaceController != null)
          TextButton(onPressed: _openExplore, child: Text(browseLabel)),
      ],
    ),
  );

  Widget _homeCategories(
    List<CatalogCategory> categories,
    HomeSectionConfig section,
    Planext4uLocalizations strings,
  ) {
    final marketplace = widget.marketplaceController;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _storefrontHeading(
          _homeSectionTitle(section, strings, fallback: strings.categories),
        ),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(1) >= 1.6 ? 122 : 96,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(
              horizontal: Planext4uSpacing.x4,
            ),
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final category = categories[index];
              return StorefrontCategoryTile(
                category: category,
                onTap: marketplace == null
                    ? null
                    : () {
                        _openExplore();
                        marketplace.selectCategory(category.id, query: '');
                      },
              );
            },
          ),
        ),
      ],
    );
  }

  CatalogVariant? _homeCartVariant(CatalogItem item) {
    if (!item.available || widget.cartController == null) return null;
    for (final variant in item.variants) {
      if (variant.available && variant.stockQuantity > 0) return variant;
    }
    return null;
  }

  Future<void> _addHomeItemToCart(CatalogItem item) async {
    final catalog = widget.controller;
    final revision = catalog.locations?.scope.revision;
    final home = catalog.state.home;
    if (home == null ||
        ![
          ...home.featuredItems,
          ...home.recommendations,
        ].any((v) => identical(v, item))) {
      return;
    }
    final cart = widget.cartController;
    final variant = _homeCartVariant(item);
    if (cart == null || variant == null) return;
    final currentLine = cart.state.cart?.items
        .where((line) => line.variantId == variant.id)
        .firstOrNull;
    final currentQuantity = currentLine?.quantity ?? 0;
    final maximum = variant.stockQuantity < variant.maxPerOrder
        ? variant.stockQuantity
        : variant.maxPerOrder;
    if (currentQuantity >= maximum) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maximum available quantity reached.')),
        );
      }
      return;
    }
    final added = await cart.setItem(variant.id, currentQuantity + 1);
    if (!mounted ||
        !identical(catalog, widget.controller) ||
        !identical(cart, widget.cartController) ||
        revision != catalog.locations?.scope.revision) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added
              ? '${item.name} added to cart.'
              : cart.state.message ?? 'Cart could not be updated safely.',
        ),
        action: added
            ? SnackBarAction(label: 'View cart', onPressed: _openCart)
            : null,
      ),
    );
  }

  void _openProduct(String itemId) {
    final marketplace = widget.marketplaceController;
    final cart = widget.cartController;
    if (marketplace == null || cart == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailScreen(
          itemId: itemId,
          marketplace: marketplace,
          cart: cart,
          onViewCart: _openCart,
        ),
      ),
    );
  }

  void _openCart() {
    final cart = widget.cartController;
    if (cart == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerCartScreen(
          controller: cart,
          onCheckout: widget.transactionController == null
              ? null
              : (value) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CheckoutReviewScreen(
                      cart: value,
                      controller: widget.transactionController!,
                      paymentLauncher: widget.paymentLauncher,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  void _openSocial({String? postId}) {
    final social = widget.socialController;
    if (social == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _socialScreen(social, postId: postId),
      ),
    );
  }

  Widget _socialScreen(SocialController social, {String? postId}) =>
      CustomerSocialScreen(
        controller: social,
        advertisementBuilder: widget.advertisementBuilder,
        initialPostId: postId,
        onMessageRecipient: widget.phase5Controller == null
            ? null
            : _openRecipientConversation,
        onOpenCommunity: widget.phase5Controller == null
            ? null
            : () => _openCommunity(0),
      );

  Future<void> _openRecipientConversation(SocialRecipientEntry entry) async {
    final controller = widget.phase5Controller;
    if (controller == null) return;
    final conversation = await controller.openRecipient(entry);
    if (!mounted) return;
    if (conversation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            controller.state.message ??
                'Messaging is currently unavailable. Please retry.',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerConversationScreen(
          controller: controller,
          conversation: conversation,
          mediaCoordinator: widget.communityMediaCoordinator,
          rtcProviderFactory: widget.socialRtcProviderFactory,
        ),
      ),
    );
  }

  void _openCommunity(int tab) {
    final controller = widget.phase5Controller;
    if (controller == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _communityScreen(controller, tab),
      ),
    );
  }

  Widget _communityScreen(Phase5Controller controller, int tab) =>
      CustomerCommunityHubScreen(
        controller: controller,
        advertisementBuilder: widget.advertisementBuilder,
        initialTab: tab,
        mediaCoordinator: widget.communityMediaCoordinator,
        rtcProviderFactory: widget.socialRtcProviderFactory,
      );

  String? get _servicePostalCode {
    final bookings = widget.serviceBookingController;
    final transactions = widget.transactionController;
    if (bookings == null ||
        bookings.isDisposed ||
        transactions == null ||
        transactions.isDisposed) {
      return null;
    }
    final location = widget.controller.locations?.scope.location;
    if (location != null) return location.postalCode;
    final addresses = transactions.state.addresses.where(
      (address) => address.serviceable,
    );
    if (addresses.isEmpty) return null;
    return addresses
        .firstWhere(
          (address) => address.isDefault,
          orElse: () => addresses.first,
        )
        .postalCode;
  }

  void _selectServices() {
    if (_destination == CustomerDestination.services) return;
    setState(() => _destination = CustomerDestination.services);
    final transactions = widget.transactionController;
    final bookings = widget.serviceBookingController;
    if (bookings != null &&
        !bookings.isDisposed &&
        transactions != null &&
        !transactions.isDisposed &&
        _servicePostalCode == null &&
        transactions.state.addresses.isEmpty &&
        transactions.state.status != TransactionStatus.loading) {
      transactions.loadCheckout();
    }
  }

  Widget _servicesTab() {
    final bookings = widget.serviceBookingController;
    final transactions = widget.transactionController;
    if (bookings == null ||
        bookings.isDisposed ||
        transactions == null ||
        transactions.isDisposed) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.empty,
        title: 'Services are unavailable',
        message: 'Check back to browse nearby professionals.',
      );
    }
    final postalCode = _servicePostalCode;
    if (postalCode != null) {
      return ServiceBookingScreen(
        controller: bookings,
        advertisementBuilder: widget.advertisementBuilder,
        postalCode: postalCode,
        initialViewerAddressId:
            widget.controller.locations?.scope.location?.addressId,
        paymentLauncher: widget.paymentLauncher,
      );
    }
    if (transactions.state.status == TransactionStatus.loading) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Finding your service location',
        message: 'Checking your saved addresses.',
      );
    }
    return Planext4uStatePanel(
      state: Planext4uViewState.empty,
      title: 'Choose a service location',
      message:
          'Use a serviceable address to see professionals and available times nearby.',
      actionLabel: 'Saved addresses',
      onAction: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CustomerAddressesScreen(controller: transactions),
        ),
      ),
    );
  }
}

class _CustomerAccountSection extends StatelessWidget {
  const _CustomerAccountSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Planext4uSpacing.x5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Planext4uSectionHeader(title: title),
        const SizedBox(height: Planext4uSpacing.x2),
        Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: ListTile.divideTiles(
              context: context,
              tiles: children,
            ).toList(),
          ),
        ),
      ],
    ),
  );
}

class _CustomerPrimaryLink extends StatelessWidget {
  const _CustomerPrimaryLink({
    required this.label,
    required this.icon,
    required this.food,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = food
        ? colors.onTertiaryContainer
        : colors.onPrimaryContainer;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final showArt =
            constraints.maxWidth >= 132 &&
            scale < 1.35 &&
            !Planext4uExperiencePolicy.dataSaverOf(context);
        final background = food
            ? colors.tertiaryContainer
            : colors.primaryContainer;
        final shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Planext4uRadii.card),
        );
        return Material(
          color: background,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showArt)
                  SizedBox(
                    height: (constraints.maxWidth * .42).clamp(64, 126),
                    child: ExcludeSemantics(
                      child: food
                          ? Image.asset(
                              'assets/images/nearby-kitchens-v1.jpg',
                              package: 'planext4u_design_system',
                              fit: BoxFit.cover,
                            )
                          : const Planext4uEditorialImage(tile: 2),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 10, 12),
                  child: Row(
                    children: [
                      if (!showArt) ...[
                        ExcludeSemantics(
                          child: Icon(icon, size: 20, color: foreground),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: foreground,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      ExcludeSemantics(
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 17,
                          color: foreground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CustomerQuickLink extends StatelessWidget {
  const _CustomerQuickLink({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.background,
    required this.foreground,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Column(
              children: [
                Planext4uIconTile(
                  icon,
                  size: 43,
                  background: background,
                  foreground: foreground,
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _CatalogServiceCollectionCard extends StatelessWidget {
  const _CatalogServiceCollectionCard({
    required this.item,
    this.onPressed,
    super.key,
  });

  final CatalogServiceCollectionItem item;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final media = item.media;
    final activeMedia =
        media != null &&
        planext4uSafeNetworkImageUrl(media.url) &&
        !media.isExpiredAt(DateTime.now().toUtc());
    return Semantics(
      button: onPressed != null,
      enabled: onPressed != null,
      label:
          '${item.title}. ${item.priceDisplay}. ${item.trust.ratingAverage.toStringAsFixed(1)} stars. '
          '${item.serviceable ? 'Available in your area.' : 'Unavailable in your area.'}',
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 112,
                child: activeMedia
                    ? Planext4uNetworkImage(
                        url: media.url,
                        semanticLabel: media.altText,
                        variants: [
                          for (final variant in media.variants)
                            Planext4uNetworkImageVariant(
                              url: variant.url,
                              width: variant.width,
                              height: variant.height,
                            ),
                        ],
                        expiresAt: media.expiresAt,
                      )
                    : Planext4uMediaPlaceholder(
                        label: 'Service image unavailable for ${item.title}',
                        icon: Icons.home_repair_service_outlined,
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(Planext4uSpacing.x3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (item.trust.verifiedProvider)
                            const Icon(
                              Icons.verified_outlined,
                              size: 20,
                              semanticLabel: 'Verified provider',
                            ),
                        ],
                      ),
                      const SizedBox(height: Planext4uSpacing.x1),
                      Text(
                        item.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const Spacer(),
                      Text(
                        item.priceDisplay,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: Planext4uSpacing.x1),
                      Text(
                        '${item.trust.ratingAverage.toStringAsFixed(1)} ★ • '
                        '${item.trust.completedBookings} completed',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (!item.serviceable)
                        const Padding(
                          padding: EdgeInsets.only(top: Planext4uSpacing.x1),
                          child: Text(
                            'Unavailable here',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
