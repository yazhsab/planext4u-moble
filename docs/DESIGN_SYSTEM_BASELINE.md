# Design-system baseline

The supplied UI Design Requirements are the initial visual contract. Phase 1 supplements them with sanitised black-box observations, a platform-neutral component contract and Figma-importable SVG golden references. Flutter widgets and generated design tokens remain the implementation authority.

## Foundations

| Token | Value | Primary use |
| --- | --- | --- |
| Navy | `#011D33` | Headers, primary text, dark surfaces |
| Teal | `#009999` | Brand accents and dark-mode primary surfaces |
| Deep teal | `#007A7A` | Light-mode primary actions with white text; AA contrast |
| Amber | `#F89F03` | Rewards, promotions, secondary actions |
| Canvas | `#FAFBFC` | Application background |
| Surface | `#FFFFFF` | Cards and sheets |
| Soft surface | `#F4F7FA` | Chips and section separation |
| Success | `#16A34A` | Completed and delivered states |
| Warning | `#F59E0B` | Pending states |
| Danger | `#DC2626` | Errors and destructive actions |

- Typography: Plus Jakarta Sans for display/headings, Inter for body, JetBrains Mono for identifiers.
- Spacing: 4 px scale; 16 px mobile edge padding; 16 px standard card padding.
- Radius: 16 dp controls, 20 dp standard cards, 28 dp hero cards and sheet top corners.
- Motion: 200-300 ms ease-out for state transitions; reduced-motion alternatives are mandatory.
- Touch targets: at least 48 × 48 dp for primary controls.
- Accessibility: WCAG 2.1 AA, complete semantics, non-colour status cues, and 130% text scaling without breakage.

## 4 November 2026 marketplace revision

The implementation now uses white navigation surfaces, a real delivery-area
header, functional search, photographic category tiles, compact editorial
campaigns and explicitly labelled illustration fallbacks. The category artwork
is an original generated asset, not a claimed seller photograph. Product media
still comes from the authorized catalog descriptor when available.

Vendor and rider workflows retain permission checks and real operational state.
Vendor quick navigation exposes orders, catalog and earnings, with the remaining
guarded routes in the workspace drawer. Sales have a dedicated dashboard card.
Localized role headers and 200% text navigation are verified. Customer order
references and timestamps use readable presentation rather than raw backend data.

The design package has 12 macOS and 12 Linux visual baselines covering light/dark
themes and normal/enlarged text. Run `bash tool/refresh_linux_goldens.sh OUTPUT
--check` for a read-only source validation using the pinned Flutter 3.41.4 image.
Use `--update-goldens` only for an intentional visual change, review the resulting
images, then copy the reviewed baselines into the package. The complete workspace
gate includes design and application tests; baselines are not production UX
acceptance for every screen.

Native launchers now use a `p4u` wordmark in the bundled Plus Jakarta Sans font,
with teal customer, navy vendor and amber rider icons. iOS assets are opaque at
all required icon sizes. Android includes legacy density assets, adaptive icons
and light/dark Android 12+ splash resources. Launch screens share the brand mark.
Regenerate with `python3 tool/generate_native_brand.py` using Pillow; the bundled
font and its OFL licence are the source, with no runtime image/font download.

The rider duty card shows actual availability and a compact location notice.
Until tracking starts, it says location sharing is off and access will be checked
when starting duty. A configured location provider is not presented as proof of
OS permission. This presentation leaves the existing location/duty guards intact.

## Required component families

- Navigation shells for customer, vendor, and rider apps.
- Buttons, inputs, OTP cells, chips, status pills, cards, sheets, dialogs, toasts, and skeletons.
- Commerce cards: product, service, restaurant, order, property, classified, wallet, and promotion.
- Socio media surfaces: feed post, reel, story tray/viewer, comment sheet, DM bubble, and shopping sticker.
- Operational surfaces: map sheet, assignment card, delivery timeline, POD capture, vendor KPI tile, data table, filter bar, and audit detail.

## Earlier 2 December 2026 mobile design

| App | Visual direction | Screen layouts revised |
| --- | --- | --- |
| Customer | Plum, soft neutral surfaces and editorial photography | Home discovery, shop search, product actions, cart, checkout, service listings, food listings, Socio entry, Homes and Classifieds discovery, and grouped account settings |
| Vendor | Cobalt, neutral work surfaces and visible queue status | Workspace navigation, business overview, next work and performance totals |
| Rider | Teal, high-contrast duty controls and clearly labelled stops | Duty status, task cards with separate pickup and drop-off, and task navigation |

The shared theme reaches authenticated screens, sign-in, onboarding, account
settings, forms, and detail routes in all three apps. Shared components give
empty, offline, loading and permission states consistent hierarchy. Product
and checkout actions stay within reach above the system navigation area.
Layouts adapt to wider windows, enlarged text, and reduced-motion preferences.
The navigation adapts from a bottom bar to a rail on wide screens. The
storefront keeps search and categories close to the top of the page.
[Material Design](https://m3.material.io/components/navigation-bar/overview)
[Apple search guidance](https://developer.apple.com/design/human-interface-guidelines/search-fields)
[Baymard product discovery research](https://baymard.com/research/homepage-and-category-usability)

The featured Shop photo is original artwork created with the built-in ImageGen
tool and stored at `packages/design_system/assets/images/storefront-market-tote-v1.jpg`.
It illustrates the category. Product media continues to use each catalog record.

> Use case: photorealistic-natural. Asset type: original mobile storefront collection tile for an Indian neighbourhood marketplace. Make a portrait, tightly framed editorial still-life photograph of a natural cotton market tote filled with fresh tomatoes, leafy greens, carrots, lemons and a plain small milk bottle, on an olive-sage green tabletop against a muted sage backdrop. Put the full tote and its recognizable produce near the center and allow breathing room around all sides so the image works as a vertical crop. Natural morning light and soft shadows, realistic colour and texture, clean high-end grocery magazine art direction. No people, lettering, logos, packaging brands or watermarks.

## Journey layouts

| Journey | Layout decisions |
| --- | --- |
| Customer discovery | An illustrated Shop feature opens the catalog. A compact Food entry and smaller shortcuts keep the other destinations easy to scan. The cards switch to text-first layouts when data saver or enlarged text is active. |
| Commerce and food delivery | Status and delivery information lead the page. Grouped items show actual prices and totals. Timelines render recorded events. Shipment confirmation uses a fixed action bar when the order permits it. |
| Service appointment | The service and appointment time lead the page. Recoverable payments appear before appointment facts and charges. Activity shows the local appointment time and the recorded event reason. |
| Wallet | Money and reward points use separate visual sections with distinct headings, icons, and balance treatments. |
| Vendor operations | The work detail sheet highlights current status and total, groups reference and scheduling details, and keeps shipment chat and carrier handoff with the order. |
| Rider operations | The duty panel gives shift status a dedicated visual treatment. The task card highlights cash collection within the pickup and drop-off flow when money is due. |
| Sign-in | Each role has a distinct opening panel and retains the configured sign-in methods. |

Flutter widgets use the Planext4U palette, bundled assets, and existing workflow
controllers. The InAllCart reference informed common browsing, checkout, and
queue patterns. Layout decisions also draw on [Baymard's product discovery
research](https://baymard.com/research/ecommerce-product-lists) and [Android's
adaptive layout guidance](https://developer.android.com/design/ui/mobile/guides/layout-and-content/adapt-layout).

## Role-based redesign

Customer uses forest green and warm off-white with a two-tile photographic
entry to Shop and Food. The tiles become text-first in narrow layouts, at
larger text sizes and with data saver enabled. Product galleries show the
position of the current seller image. Checkout surfaces payment recovery
before delivery choices. Order tracking anchors confirmation to the bottom
when the order allows it. Service details surface the unavailable state when there are zero appointment times.

Vendor uses a navy business summary with an approval cue, recorded sales and
active work. Pending work remains close to the top. Inventory and points
metrics reflow when the window narrows or text grows. Rider uses contrasting
duty states with clearly labelled start and end actions. Assignment, location
and earnings still use their corresponding reported state.

The redesign shares new typography, navigation, inputs, status treatments,
form sections, action bars and empty states across all three Flutter apps.
Dark mode and larger text are part of the visual regression matrix.
[Material 3 foundations](https://m3.material.io/foundations/)
[Android adaptive layouts and touch targets](https://developer.android.com/guide/topics/large-screens/user-interface?hl=en)

All three development builds were installed on Android and checked against
the laptop gateway. The review records 44 screenshots, including the Customer
home in dark mode and at 150% system text size. The full workspace gate passed
1,576 tests, and all 37 Linux design-system tests passed against the reviewed
baselines. [Android screenshots](../../client-review/2026-12-02/role-based-mobile-redesign/Planext4U-Android-Screenshots.zip)
[Validation summary](../../client-review/2026-12-02/role-based-mobile-redesign/validation/summary.json)

The two category photographs were generated with the built-in ImageGen tool
and stored in the design system asset directory. Each illustrates its category.

- `nearby-market-v1.jpg` — Use case: photorealistic-natural. Asset type: compact full-bleed shopping category photo for the original PlaNext4U mobile storefront in India. Photograph an open natural jute shopping tote overflowing with vivid everyday Indian market produce, including fresh green coriander, a yellow bell pepper, small tomatoes, okra and leafy greens. Place the tote in the center, lower third, against a single warm lime-green studio backdrop, with directional afternoon sunlight, visible natural textures and confident modern commerce art direction. Landscape 3:2 with conservative crop room on all sides, still legible at 170 pixels wide. No text, people, packaging, logos or watermark.
- `nearby-kitchens-v1.jpg` — Use case: photorealistic-natural. Asset type: compact full-bleed food category photo for the original PlaNext4U mobile storefront in India. Modern Indian food editorial still life. Show one textured bronze plate holding a crisp folded masala dosa, small metal cups of coconut chutney and sambar, and a few curry leaves on a deep terracotta backdrop. Centered appetizing composition with conservative crop room suitable for a short landscape tile, visible crispy texture, sunlit highlights and a simple warm color field. Landscape 3:2. No text, hands, people, packaging, logos or watermark.

## Current mobile UI

The InAllCart archive was reviewed for common commerce and operations journeys.
The Flutter layout, colors, copy treatments and original illustrations belong
to Planext4U. The design follows the current guidance on visual hierarchy,
adaptive typography and distinctly selected navigation controls. The bottom
bar displays the selected destination label on compact phones with large text.
[Material 3 Expressive](https://m3.material.io/)
[Apple layout guidance](https://developer.apple.com/design/human-interface-guidelines/layout)

| Journey | Design and interaction |
| --- | --- |
| Customer home and search | The Shop feature has a split photographic layout. Food uses a separate compact entry with its own imagery. Services, Homes, Classifieds and Socio stay visible below, and emergency assistance has a distinct action. The location, search and cart controls stay in reach. Category photos give way to text-led controls in compact layouts, with enlarged text or in data saver. |
| Shop and product detail | Search results keep a consistent gallery grid at standard sizes and switch to a single column for compact or large-text layouts. The product gallery uses seller media and retains its availability state. Product actions remain below the scroll area. |
| Cart, checkout and order tracking | Checkout puts earlier payment recovery first and pairs the current order total with the place-order action. The action uses the server quote and available payment methods. Tracking keeps status, evidence and allowed confirmation actions distinct. |
| Food | Restaurant cards separate verified status, cuisine, preparation and delivery fee. Menus show quantity before item customization, and the review button counts all units. Required option groups remain independently selectable. |
| Services | Provider identity sits with the service name. Price and duration are grouped for comparison, while verification and completed jobs appear separately. Active booking screens retain their appointment, payment and activity hierarchy. |
| Homes and Classifieds | Homes puts the search and optional area controls together, then provides clearly selected All, Buy and Rent views. Classifieds groups search, category and geography before the listing and inquiry tools. Each directory has its own empty-state treatment. The home listing form separates listing details from property location, and the classified wizard spaces essential contact and description fields. |
| Socio | Create post and Stories, reels and messages sit above the feed and scroll with it. Feed states retain distinct loading, unavailable and empty treatments. |
| Wallet and account | Money and reward points keep separate summaries. Account links are grouped into a directory. The edit-profile screen separates verified contact details from editable fields and anchors Save profile. Appearance and notification settings describe their own scope. Support anchors New ticket. |
| Vendor | The overview puts the next actionable item within reach. Orders and bookings distinguish Active and History before order type filters. Work details keep status, totals and handoff together. Earnings uses a balance summary above the payout action and ledger. |
| Rider | Duty distinguishes the active state from the off-duty state. Tasks use individually labeled Offers, Active jobs and History controls that stack at large text sizes. The empty Offers view links back to Duty when the rider can reach it. All pickup recovery and delivery evidence controls follow the existing task state. |
| Partner sign-in | The sign-in page identifies the role, groups email and password for autofill and keeps the configured provider choices reachable. |

The Android review captures the rendered screens with development accounts on the
laptop gateway. The coverage log records the routes reached and any state the
laptop fixtures could not demonstrate. [Screens and Android evidence](../../client-review/2026-12-02/page-by-page-mobile-design/)

## Account access and onboarding

Customer, Vendor and Rider use the same sign-in interaction with their own
headings and role colors. The page displays the configured sign-in methods.
Email and phone use separate views. Switching between them keeps the email
draft and any active SMS challenge. The SMS confirmation shows where the
code was sent and gives the user a way to change the number. Password
visibility is explicit. In-progress sign-in prevents overlapping requests.

Customer location setup keeps the option to continue without location in a
bottom action bar. The manual search keeps its title compact so the field and
results can be reached while the keyboard is open. The existing location
permission, serviceability and Google Maps attribution rules apply. Tests cover
the localized location flow at 320 logical pixels and 200% text size.

Vendor registration groups legal identity fields. The application page shows
progress during onboarding and displays available verification records after
approval. Rider registration groups
vehicle and service-area details separately from on-duty location consent and
document submission. Controls follow the approval and provider states reported
by the application services.

The [Android review artifacts](../../client-review/2026-12-02/mobile-access-and-onboarding/)
contain development builds for the laptop gateway. The
[page-by-page Android walkthrough](../../client-review/2026-12-02/mobile-access-and-onboarding/Planext4U-Android-Page-by-Page.zip)
includes the refreshed pages and the earlier captures for shopping, services,
food, marketplace, social, account and operations. Device walkthroughs for
additional provider-dependent states require suitable fixtures and provider
accounts.
[2026 mobile commerce UX research](https://baymard.com/research-articles/mobile-app-ux-trends)
[Android accessibility guidance](https://developer.android.com/guide/topics/ui/accessibility/apps)

## Fidelity gates

1. Token/component contract and Figma-importable golden-reference approval.
2. Flutter widget catalogue on phone and tablet breakpoints.
3. Golden tests in light/dark themes and EN plus one long-string locale.
4. Accessibility scan and keyboard/screen-reader walkthrough.
5. Approved visual comparison against the live POC for every retained flow.
