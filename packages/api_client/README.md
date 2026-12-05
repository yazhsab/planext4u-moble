# Planext4u API client

Contract-generated models and a bounded, cancellation-aware networking policy
shared by the customer, vendor and rider Flutter applications.

## Usage

```dart
import 'package:planext4u_api_client/planext4u_api_client.dart';

final transport = IoApiTransport();
final client = ApiClient(
  baseUrl: config.apiBaseUrl,
  transport: transport,
  authSession: secureAuthSession,
);
final health = await CommonApi(client).getHealth();
```

The application owns `IoApiTransport` and must call `close()` when its dependency
scope is disposed. Access and refresh tokens remain behind `ApiAuthSession`; they
must come from the platform secure-storage adapter, never compile-time config.

Use `ApiRequest.get` for replay-safe reads. Mutations default to no replay. Use
`ApiRequest.command` only where the backend explicitly supports idempotency; it
creates and preserves an `Idempotency-Key` across the bounded retry sequence.

## Contract generation

The checked-in OpenAPI snapshot and problem fixture are mechanically copied from
the backend repository and recorded in `contracts/provenance.json`. From the
workspace root, refresh them with:

```sh
dart run packages/api_client/tool/generate_contracts.dart \
  --sync-from=/absolute/path/to/planext4u-backend/api/openapi/common.openapi.json \
  --fixture-from=/absolute/path/to/planext4u-backend/api/fixtures/problem.json \
  --catalog-from=/absolute/path/to/planext4u-backend/api/openapi/catalog.openapi.json \
  --media-from=/absolute/path/to/planext4u-backend/api/openapi/media.openapi.json \
  --commerce-from=/absolute/path/to/planext4u-backend/api/openapi/commerce.openapi.json \
  --commerce-fixture-from=/absolute/path/to/planext4u-backend/api/fixtures/commerce_cart.json \
  --transaction-from=/absolute/path/to/planext4u-backend/api/openapi/transaction.openapi.json \
  --notification-from=/absolute/path/to/planext4u-backend/api/openapi/notification.openapi.json \
  --support-from=/absolute/path/to/planext4u-backend/api/openapi/support.openapi.json \
  --identity-from=/absolute/path/to/planext4u-backend/api/openapi/identity.openapi.json \
  --configuration-from=/absolute/path/to/planext4u-backend/api/openapi/configuration.openapi.json \
  --checkout-quote-from=/absolute/path/to/planext4u-backend/api/fixtures/checkout_quote.json \
  --payment-from=/absolute/path/to/planext4u-backend/api/fixtures/payment.json \
  --order-from=/absolute/path/to/planext4u-backend/api/fixtures/order.json \
  --wallet-from=/absolute/path/to/planext4u-backend/api/fixtures/wallet.json \
  --booking-from=/absolute/path/to/planext4u-backend/api/openapi/booking.openapi.json \
  --service-booking-from=/absolute/path/to/planext4u-backend/api/fixtures/service_booking.json \
  --supply-from=/absolute/path/to/planext4u-backend/api/openapi/supply.openapi.json \
  --food-from=/absolute/path/to/planext4u-backend/api/openapi/food.openapi.json \
  --fulfillment-from=/absolute/path/to/planext4u-backend/api/openapi/fulfillment.openapi.json \
  --vendor-program-from=/absolute/path/to/planext4u-backend/api/fixtures/vendor_program.json \
  --food-order-from=/absolute/path/to/planext4u-backend/api/fixtures/food_order.json \
  --rider-assignment-from=/absolute/path/to/planext4u-backend/api/fixtures/rider_assignment.json \
  --advertising-from=/absolute/path/to/planext4u-backend/api/openapi/advertising.openapi.json \
  --social-from=/absolute/path/to/planext4u-backend/api/openapi/social.openapi.json \
  --social-feed-from=/absolute/path/to/planext4u-backend/api/fixtures/social_feed.json \
  --local-verticals-from=/absolute/path/to/planext4u-backend/api/openapi/local_verticals.openapi.json \
  --emergency-from=/absolute/path/to/planext4u-backend/api/openapi/emergency.openapi.json \
  --governance-from=/absolute/path/to/planext4u-backend/api/openapi/governance.openapi.json \
  --home-fixture-from=/absolute/path/to/planext4u-backend/api/fixtures/home_listing.json \
  --classified-fixture-from=/absolute/path/to/planext4u-backend/api/fixtures/classified_listing.json \
  --emergency-fixture-from=/absolute/path/to/planext4u-backend/api/fixtures/emergency_request.json \
  --governance-fixture-from=/absolute/path/to/planext4u-backend/api/fixtures/governance_dashboard.json
```

Do not hand-edit `lib/src/generated/*.g.dart`. CI and the root verification gate
reject a stale or modified snapshot:

```sh
dart run packages/api_client/tool/generate_contracts.dart --check
dart run melos run verify
```

## Network guarantees

- one refresh attempt and replay only for safe or idempotent requests;
- at most three attempts with capped exponential jitter;
- retry only for transport/timeouts or 408, 429, 502, 503 and 504 responses;
- `Retry-After` capped at 30 seconds;
- per-attempt timeout, active cancellation, 2 MiB response limit and no redirects;
- stable correlation and idempotency identifiers across attempts;
- typed authentication, authorization, validation, conflict, rate-limit,
  dependency, transport, timeout, cancellation, contract and unknown failures;
- metadata-only diagnostics. URLs, bodies, tokens and idempotency keys are not
  part of the diagnostics interface.


## Private media upload lifecycle

`PrivateMediaUploads` uses the authenticated API for presign and completion,
then sends a credential-free PUT through its own object transport. It validates
purpose, size, type, checksum headers, expiry and HTTPS before sending bytes.
HTTP object URLs are allowed only when development mode explicitly enables
them. Signed URLs and file bytes are not persisted or included in API telemetry.

Completion must return READY before an opaque ID can enter a domain request.
If processing is pending or unavailable after PUT, repeating the same upload
within the session resumes completion without another object PUT. Delivery
photo and signature uploads include their task ID as `resourceId`; a mismatched
completion is rejected. Closing the session cancels outstanding requests and
clears pending references.

The experience package supplies community, POD and private document adapters.
Customer and role runtimes own their upload session and close it on logout.
Vendor/rider document capture is independent of bank-provider availability.
Both role apps now use the backend's provider-neutral hosted bank verification
flow, open the provider in an external browser, resume scoped sessions and use
only provider-verified masked account metadata. A configured backend bridge is
required for bank verification and rider submission. Opaque document IDs persist
encrypted across app restarts and are cleared on sign-out. The vendor iOS target declares camera access for document capture.

The media, supply and fulfillment contract snapshots record a paired backend working-tree override in
`contracts/provenance.json`; pin it to the reviewed backend commit before a
release. On-device Android/iOS and real storage/scanner/processor acceptance
must accompany source-test evidence.
