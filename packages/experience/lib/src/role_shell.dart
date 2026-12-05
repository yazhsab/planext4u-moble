import 'package:flutter/material.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'localization.dart';

enum RoleCapability {
  vendorOverview,
  vendorOrders,
  vendorBookings,
  vendorCatalog,
  vendorPromotions,
  vendorEarnings,
  riderDuty,
  riderAssignments,
  riderEarnings,
  riderEmergency,
  profile,
}

final class RoleDestination {
  const RoleDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.capability,
    this.featureFlag,
  });

  final String id;
  final String label;
  final IconData icon;
  final RoleCapability capability;
  final String? featureFlag;
}

typedef RoleDestinationBuilder =
    Widget Function(BuildContext context, RoleDestination destination);

/// Lets workspace cards link to the same authorized destinations as the shell.
final class RoleWorkspaceNavigation extends InheritedWidget {
  const RoleWorkspaceNavigation({
    required this.destinations,
    required this.onSelect,
    required super.child,
    super.key,
  });

  final List<RoleDestination> destinations;
  final ValueChanged<String> onSelect;

  static VoidCallback? action(BuildContext context, String destinationId) {
    final navigation = context
        .dependOnInheritedWidgetOfExactType<RoleWorkspaceNavigation>();
    if (navigation == null ||
        !navigation.destinations.any((item) => item.id == destinationId)) {
      return null;
    }
    return () => navigation.onSelect(destinationId);
  }

  @override
  bool updateShouldNotify(RoleWorkspaceNavigation oldWidget) =>
      destinations != oldWidget.destinations || onSelect != oldWidget.onSelect;
}

abstract final class RoleNavigationPolicy {
  static List<RoleDestination> destinations({
    required AppRole applicationRole,
    required Set<AppRole> grantedRoles,
    required Set<RoleCapability> capabilities,
    required Map<String, bool> featureFlags,
  }) {
    if (!grantedRoles.contains(applicationRole)) return const [];
    final candidates = switch (applicationRole) {
      AppRole.vendor => _vendorDestinations,
      AppRole.rider => _riderDestinations,
      AppRole.customer => const <RoleDestination>[],
    };
    return List.unmodifiable(
      candidates.where(
        (destination) =>
            capabilities.contains(destination.capability) &&
            (destination.featureFlag == null ||
                featureFlags[destination.featureFlag] == true),
      ),
    );
  }
}

const _vendorDestinations = <RoleDestination>[
  RoleDestination(
    id: 'overview',
    label: 'Overview',
    icon: Icons.dashboard_outlined,
    capability: RoleCapability.vendorOverview,
  ),
  RoleDestination(
    id: 'orders',
    label: 'Orders',
    icon: Icons.receipt_long_outlined,
    capability: RoleCapability.vendorOrders,
    featureFlag: 'vendor_orders',
  ),
  RoleDestination(
    id: 'catalog',
    label: 'Catalog',
    icon: Icons.inventory_2_outlined,
    capability: RoleCapability.vendorCatalog,
    featureFlag: 'vendor_catalog',
  ),
  RoleDestination(
    id: 'bookings',
    label: 'Bookings',
    icon: Icons.event_available_outlined,
    capability: RoleCapability.vendorBookings,
    featureFlag: 'vendor_bookings',
  ),
  RoleDestination(
    id: 'promotions',
    label: 'Promotions',
    icon: Icons.campaign_outlined,
    capability: RoleCapability.vendorPromotions,
    featureFlag: 'vendor_promotions',
  ),
  RoleDestination(
    id: 'earnings',
    label: 'Earnings',
    icon: Icons.account_balance_wallet_outlined,
    capability: RoleCapability.vendorEarnings,
    featureFlag: 'vendor_earnings',
  ),
  RoleDestination(
    id: 'profile',
    label: 'Profile',
    icon: Icons.store_outlined,
    capability: RoleCapability.profile,
  ),
];

const _riderDestinations = <RoleDestination>[
  RoleDestination(
    id: 'duty',
    label: 'Duty',
    icon: Icons.toggle_on_outlined,
    capability: RoleCapability.riderDuty,
  ),
  RoleDestination(
    id: 'assignments',
    label: 'Tasks',
    icon: Icons.route_outlined,
    capability: RoleCapability.riderAssignments,
    featureFlag: 'rider_assignments',
  ),
  RoleDestination(
    id: 'earnings',
    label: 'Earnings',
    icon: Icons.account_balance_wallet_outlined,
    capability: RoleCapability.riderEarnings,
    featureFlag: 'rider_earnings',
  ),
  RoleDestination(
    id: 'emergency',
    label: 'Emergency',
    icon: Icons.emergency_outlined,
    capability: RoleCapability.riderEmergency,
    featureFlag: 'rider_emergency',
  ),
  RoleDestination(
    id: 'profile',
    label: 'Profile',
    icon: Icons.person_outline,
    capability: RoleCapability.profile,
  ),
];

final class AuthenticatedRoleShell extends StatefulWidget {
  const AuthenticatedRoleShell({
    required this.applicationRole,
    required this.grantedRoles,
    required this.capabilities,
    required this.featureFlags,
    required this.environmentLabel,
    this.destinationBuilder,
    this.onSignOut,
    super.key,
  });

  final AppRole applicationRole;
  final Set<AppRole> grantedRoles;
  final Set<RoleCapability> capabilities;
  final Map<String, bool> featureFlags;
  final String environmentLabel;
  final RoleDestinationBuilder? destinationBuilder;
  final Future<void> Function()? onSignOut;

  @override
  State<AuthenticatedRoleShell> createState() => _AuthenticatedRoleShellState();
}

class _AuthenticatedRoleShellState extends State<AuthenticatedRoleShell> {
  String? _selectedId;

  void _select(String id) => setState(() => _selectedId = id);

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final theme = Theme.of(context);
    final destinations = RoleNavigationPolicy.destinations(
      applicationRole: widget.applicationRole,
      grantedRoles: widget.grantedRoles,
      capabilities: widget.capabilities,
      featureFlags: widget.featureFlags,
    );
    if (!widget.grantedRoles.contains(widget.applicationRole)) {
      return const Scaffold(
        body: SafeArea(
          child: Center(
            child: Planext4uStatePanel(
              state: Planext4uViewState.permissionDenied,
              title: 'This account can’t use this app',
              message: 'Sign in with an account that has the required role.',
            ),
          ),
        ),
      );
    }
    if (destinations.isEmpty) {
      return const Scaffold(
        body: SafeArea(
          child: Center(
            child: Planext4uStatePanel(
              state: Planext4uViewState.permissionDenied,
              title: 'No permissions assigned',
              message: 'Ask an administrator to grant access for this app.',
            ),
          ),
        ),
      );
    }
    final destination = destinations.firstWhere(
      (item) => item.id == _selectedId,
      orElse: () => destinations.first,
    );
    final selectedIndex = destinations.indexOf(destination);
    return LayoutBuilder(
      builder: (context, constraints) {
        final destinationLabel = strings.destinationLabel(destination.id);
        final roleLabel = strings.roleLabel(widget.applicationRole.name);
        final useNavigationRail =
            destinations.length > 1 && constraints.maxWidth >= 840;
        final useNavigationDrawer =
            !useNavigationRail && destinations.length > 5;
        final primaryDestinations = useNavigationDrawer
            ? destinations
                  .where(
                    (item) => const {
                      'overview',
                      'orders',
                      'catalog',
                      'bookings',
                    }.contains(item.id),
                  )
                  .take(4)
                  .toList(growable: false)
            : destinations;
        final primaryIndex = primaryDestinations.indexOf(destination);
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final content = Planext4uReadingPane(
          maxWidth: 800,
          child:
              widget.destinationBuilder?.call(context, destination) ??
              Planext4uStatePanel(
                state: Planext4uViewState.empty,
                title: destinationLabel,
                message:
                    '$roleLabel ${destinationLabel.toLowerCase()} '
                    'is permission-verified and ready for its domain workflow.',
              ),
        );
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            toolbarHeight: 64 * textScale.clamp(1.0, 1.7),
            title: Row(
              children: [
                Planext4uIconTile(
                  widget.applicationRole == AppRole.vendor
                      ? Icons.storefront_rounded
                      : Icons.two_wheeler_rounded,
                  size: 38,
                  background: theme.colorScheme.primary,
                  foreground: theme.colorScheme.onPrimary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Planext4u $roleLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        destinationLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              if (constraints.maxWidth >= 600)
                Semantics(
                  label: 'Build environment: ${widget.environmentLabel}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Planext4uSpacing.x4,
                    ),
                    child: Center(
                      child: Text(
                        widget.environmentLabel.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.onSignOut != null)
                IconButton(
                  tooltip: strings.signOut,
                  onPressed: () => widget.onSignOut!(),
                  icon: const Icon(Icons.logout),
                ),
            ],
          ),
          drawer: useNavigationDrawer
              ? Drawer(
                  child: SafeArea(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(
                        vertical: Planext4uSpacing.x3,
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Planext4uSpacing.x6,
                            Planext4uSpacing.x3,
                            Planext4uSpacing.x4,
                            Planext4uSpacing.x3,
                          ),
                          child: Text(
                            strings.workspace,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        for (
                          var index = 0;
                          index < destinations.length;
                          index++
                        )
                          ListTile(
                            selected: index == selectedIndex,
                            contentPadding:
                                const EdgeInsetsDirectional.fromSTEB(
                                  16,
                                  2,
                                  12,
                                  2,
                                ),
                            leading: Icon(destinations[index].icon),
                            title: Text(
                              strings.destinationLabel(destinations[index].id),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Icon(
                              index == selectedIndex
                                  ? Icons.check_rounded
                                  : Icons.chevron_right_rounded,
                            ),
                            onTap: () {
                              _select(destinations[index].id);
                              Navigator.of(context).pop();
                            },
                          ),
                      ],
                    ),
                  ),
                )
              : null,
          body: SafeArea(
            child: Row(
              children: [
                if (useNavigationRail)
                  NavigationRail(
                    scrollable: true,
                    extended: constraints.maxWidth >= 1100,
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (index) =>
                        _select(destinations[index].id),
                    destinations: [
                      for (final item in destinations)
                        NavigationRailDestination(
                          icon: Icon(item.icon),
                          label: Text(strings.destinationLabel(item.id)),
                        ),
                    ],
                  ),
                if (useNavigationRail) const VerticalDivider(width: 1),
                Expanded(
                  child: RoleWorkspaceNavigation(
                    destinations: destinations,
                    onSelect: _select,
                    child: content,
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: useNavigationRail || destinations.length == 1
              ? null
              : Builder(
                  builder: (navigationContext) => Planext4uNavigationBar(
                    selectedIndex: primaryIndex < 0
                        ? primaryDestinations.length
                        : primaryIndex,
                    onDestinationSelected: (index) {
                      if (index == primaryDestinations.length) {
                        Scaffold.of(navigationContext).openDrawer();
                      } else {
                        _select(primaryDestinations[index].id);
                      }
                    },
                    destinations: [
                      for (final item in primaryDestinations)
                        NavigationDestination(
                          icon: Icon(item.icon),
                          label: strings.destinationLabel(item.id),
                        ),
                      if (useNavigationDrawer)
                        NavigationDestination(
                          icon: const Icon(Icons.more_horiz),
                          label: strings.workspace,
                        ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
