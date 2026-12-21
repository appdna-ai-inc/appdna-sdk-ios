# Changelog

All notable changes to the AppDNA iOS SDK are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed
- On an onboarding flow published under `settings.placement_rules: 4` (set by the console on every publish from now on), a block
  inside a `row`, `stack`, `carousel` page, `multi_buttons` group or `section_background` follows its own `visibility_condition`,
  judged against the same answers as a block on the step (completed steps, hook data and the open step's live inputs). A `row`,
  `stack`, `carousel` or `multi_buttons` group whose every child is hidden takes no space and no gap, and a hidden carousel page has
  no dot. Before, every child of a container was drawn whatever its condition, while the console preview showed one. A flow
  published under rules 1 to 3 draws exactly as before until it is published again. See
  [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).

### Fixed

- A bottom-sheet or centred-card paywall whose page background is set through `value` (`{ "type": "color", "value": "#0B1026" }`, as the console and the paywall generator write it) fills its sheet with that colour. It drew a white band with the grab handle above dark content, because the sheet was filled from `color` only. A gradient page fills it with its first stop. A background with `color` draws as before. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#bottom-sheet-and-centred-card).

### Added

- An onboarding measurement picker (`wheel_picker` with a measurement type) can draw a unit as two columns, feet and inches: `parts` on the unit, on the `wheel` and `dial` styles. Its unit can follow another answer on the step (`field_config.unit_source`), so one switch drives several pickers; switching converts and the stored base value does not change. `field_config.show_value: false` hides the value above the picker. An `input_toggle` with `field_config.label_off` draws a centred two-sided switch, the side not selected in `inactive_label_color`. Unset keeps today's look. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).

### Fixed

- A server-driven screen, an onboarding step with blocks inside containers, a survey or an in-app message opened from a **Debug** build on a real iPhone no longer risks crashing with "Thread stack size exceeded". Their renderers' Debug stack use is now a fraction of a device's 1 MB main thread (a screen's paywall sections alone needed more than that). Release (App Store) builds were never affected, and nothing changes in how any of them looks or behaves.

### Fixed

- In dark appearance, a paywall CTA or an onboarding button on the system page whose dark fill is turned into a light button now gets a readable label when no label colour is set. The label was drawn in the default white on the new light fill and could not be read. An `outline` or `text` button keeps its own colour for its label, judged against the page. Light appearance is unchanged. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall) and [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).

### Fixed
- On an onboarding flow published under `settings.placement_rules` 1 to 3, a `carousel` page whose own
  `visibility_condition` needs an answer to hold (for example a `when_equals` on an earlier answer) is drawn, as every other container child is under
  those rules and as Android draws it. Before, its page came out empty. Under rules 4 a page still follows its condition. See
  [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).

## [1.0.96] — 2026-12-18

### Added

- An onboarding flow or step takes `bottom_zone_edge`: a full-width line along the top of the pinned button's area, a soft glow on it (`shade_color`, `shade_height`), the area's own fill down to the screen's bottom edge, and the space from the edge to the first button. A step's own replaces the flow's and `{ "hidden": true }` removes it there. Unset draws nothing and moves nothing. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- `settings.progress_highlight_color` draws a lighter strip inside the fill of an onboarding flow's continuous progress bar, along its top, with `progress_highlight_height` and `progress_highlight_top` to size and place it. Unset draws the bar as before. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A paywall's close control takes `dismiss.inset_top` (its distance below the status bar), `dismiss.inset_side` (from the screen's side) and `dismiss.tile_size` (the size its background is drawn at), and the separate Back button takes the same three under `dismiss.back`. The tap area stays at least 44 points around a smaller background. A header's reserved space and a first section's top margin follow the control. Unset keeps today's placement. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- A paywall's `plans` section takes `selected_border_width` and `unselected_border_width` (0 to 8) for the plan cards' borders, drawn outside `card_padding`. Unset keeps 2 on the selected card and 1 on the others. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- A paywall's pointed CTA button (`cta_shape: "pointed"`) can have rounded corners: `cta_point_corner_radius`, 0 to 24. Unset keeps them sharp; the button's own corner radius still applies only to a rounded button. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- A `speech_bubble` block takes `field_config.bubble_corner_radius` (0 to 40). Unset keeps 16. A tail under the bubble starts past a corner larger than 24. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding step takes `center_zone_fill: true` (at the step root, in its `layout` or in its `config`): the blocks of its centre zone are centred in the space between the top zone and the bottom zone, at least 32 under the top zone; taller ones scroll as before. Unset keeps them 32 under the top zone.
- `settings.back_button_style.icon_stroke_width` (0.5 to 6 points) sets the line thickness of the onboarding back control's arrow or chevron. `icon_width` (8 to 40) sets its width apart from its height, `icon_size`. With either set, a chevron (`‹`, `<`) is drawn `icon_size` high instead of as a font character. Unset keeps today's drawing.
- A `speech_bubble` block takes `field_config.bubble_line_height` (1 to 3 times the copy's size), `bubble_padding_vertical` and `bubble_padding_horizontal` (0 to 48). Unset keeps today's lines, 12 and 16.
- A block's dashed border takes `block_style.border_dash_length` and `border_dash_gap` (1 to 40 points). Unset keeps dashes of 8 with gaps of 4.
- An onboarding step's (or the flow's) background picture takes `background.image_pin_top: true`: it stays at the top, as wide as the screen and as high as its own shape makes it, over the background's `color`, so it does not grow over the text under it on a taller phone. Unset keeps filling the screen by `image_fit`.
- An onboarding flow takes `progress_inset_left` and `progress_inset_right` (0 to 160 points): where the progress bar starts and ends, measured from the screen's edges, in the top row or above or below it. One alone counts for both and centres the bar. Unset keeps its usual place.
- **Paywall top-row title, price-first rows, rating colour, leading-avatar testimonial** (`dismiss.nav_title`; `grouped_list` `row_style: price_first` + `selection_indicator: check`; `app_rating` `star_color` + `caption_position: below`; testimonial `layout: avatar_leading`). See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#top-row-title-price-first-rows-rating-colour-and-leading-avatar-testimonial).
- **Survey question avatar** (`questions[].image_style: avatar`): the image above the question as a 40pt circle. See [Surveys](https://docs.appdna.ai/sdks/ios/surveys).
- **Paywall plans: one plan first, with a "show other plans" link** (`plans` section `more_plans_label`): the section starts collapsed to the selected / default plan as plain text under a centred link that reveals every plan (a `single_hero` section reveals as a list, so one tap shows every plan). See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#one-plan-first-with-a-show-other-plans-link).
- A card-layout `timeline` item can draw an image in its disc: `timeline_items[].image_url` fills the 28-point circle,
  clipped to it, in place of the item's `icon` until the item is completed (a blank value counts as unset). The console's
  per-item **Marker image** field sets it.
- An `agreement` block's checkbox size is authorable: `field_config.checkbox_size` (points, 16-40; unset 22, as before),
  the tick scaling with it, on the single consent and every row of `consents`. `checkbox_corner_radius` is now clamped to
  half the side (0-11 on the default box, as before). The console's **Checkbox size** slider sets it.
- A paywall `features` section's `icon_weight` (`thin`, `regular` or `bold`): an item whose `icon` is `check` (or
  `checkmark`) is drawn as a stroked check of that weight, the console's own check shape, on both platforms.
  Unset keeps today's glyph.
- An award's `laurel_size` (a `social_proof` block's `field_config`, a paywall `social_proof` section's config): the
  laurel branches' height in points, 24–96, default 44.
- Paywall plans: the plan name can take its own colour and size on the selected card and on the others
  (`selected_name_color`, `selected_name_font_size`, `unselected_name_color`, `unselected_name_font_size` on the plans
  section, `vertical_stack`). The name follows the selection. A plan's own `label_color` / `label_font_size` still wins.
  Unset draws today's name.
- Paywall review stars: `star_size` (8-40) and `star_style` (`filled` / `outline`) on a `social_proof` app rating and a
  `reviews_carousel`. `outline` draws earned stars as outlines in `star_color` and fades the unearned ones. Unset draws
  today's stars.

### Changed

- **Visible change on published paywalls with a pale gradient page:** a paywall page painted with a gradient whose every stop is light is read as its darkest stop, so the text nobody coloured (the header title, plan names and prices, the segmented price line, feature rows) is dark on it, and the unauthored tiles, trial and savings colours follow that light page, as onboarding steps already do. It was read as an unknown page, which takes white text, so on a pale gradient that text was white on near-white. A gradient with any darker stop, an image and a video page are unchanged. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- **Visible change on published onboarding flows:** a headline slider (`slider_style: "headline"`) takes only its track's 4 points of height, 12 below the stop icons, as the console previews it; the row was 24 points (31 dp on Android) tall or more, so the blocks under it move up by about 20 to 25. The thumb is centred on its value at both ends of the track. The touch area stays at least 44 points (48 dp). Other slider styles are unchanged. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- **Visible change on published line charts:** a `chart` line with `smooth` on (the default) is one smooth curve through its points. It was drawn flat at every point, so a rising series looked like a staircase. The new curve never passes the values it runs between, and two points draw a straight line. Charts with `smooth: false` and bar charts are unchanged. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- **Visible change on published sign-in steps:** in a `social_login` block with `button_text_align: "leading"`, every button's icon sits in one column as wide as the widest icon, so the labels line up. Each label used to start right after its own icon, up to 11 points apart; a button without an icon keeps the column empty. Centred buttons and `provider_layout: "icon_row"` are unchanged. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- **Visible change on published paywalls:** a paywall with no `layout.padding` draws its page padding at **24** on every side, as the console does. It was 20, so its content is 8 points narrower and starts 4 lower. **Not every paywall changes:** one with a stored `layout.padding` keeps its value, and the console editor stores one on every save (20 until now), so a paywall saved there looks the same. Set `layout.padding: 20` to keep the old look on the others. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- **Visible change on published onboarding flows:** a text style's `text_decoration` (`underline`, `line-through`, or both) is drawn on every surface that takes a text style, as the console draws it: onboarding steps, message content blocks and surveys as well as paywalls. Outside a paywall it was ignored, so text set to underlined or struck through now shows it. A paywall plan with its own name or price weight keeps the decoration too. iOS 15 still draws the text plain.
- On a flow published from now on (`settings.placement_rules: 3`) the Android SDK starts a step's content where this SDK always starts it. Nothing moves on iOS.
- On an onboarding flow **published from now on** (`settings.placement_rules: 3`, set by the console on every publish), the row with the back control, the progress bar and the nav accessory ends where the console previews it. A flow published before keeps its row exactly as it is until it is published again. A bar placed in the row (`progress_placement: "nav_row"`) starts 60 points from the left edge and ends 16 from the right. Before, it runs from 75 to 24 on iOS and from 84 to 84 on Android, where a skip link, a pill or a step counter also sits 48 further in because room is kept for a close button that is not shown. The row's inset (`dismiss_button_style.inset`, 8 unset) still moves both ends. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding#the-top-bar).
- On an onboarding flow **published from now on** (`settings.placement_rules: 3`), a back sign written as a character (`back_button_style.icon`, such as `‹`) sits in the middle of its place, also in a disc. The font put it lower. Its size and weight stay, and a flow published before does not change until it is published again.
- **A pending purchase never shows the paywall's failure banner.** A paywall purchase that ends pending (Ask to Buy, or a
  payment the store has not confirmed yet) has not failed: it completes later through `onPurchaseCompleted`. It no longer
  runs `post_purchase.on_failure` even when one is authored (`show_error` or `retry` showed "Payment failed", and
  `dismiss` closed the paywall). The paywall stays open with its button enabled. Unchanged: `purchase_pending` and
  `onPaywallPurchaseFailed(errorType: "pending")`. A real failure still runs `on_failure` as before.
- **Visible change on published surveys:** a survey with `appearance.dismiss_allowed: false` can no longer be swiped down: it stays on screen until Submit, as the ✕ and "Not now" it already hides suggest. After Submit the thank-you closes as before. Unset or `true` is unchanged. See [Surveys](https://docs.appdna.ai/sdks/ios/surveys).
- **Visible change on published paywalls:** the selected plan's price line under a `segmented_toggle` takes the plans section's authored price colour (`style.elements.price.text_style.color`), as Android and the console draw it; the period beside it follows at 70%. It was always the page ink. Unset is unchanged. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- **Visible change on published paywalls:** in a `single_hero` plans section, the hero card draws the selected border only while it is the selected plan, as on Android. Once another plan is chosen under "More options", the hero takes the unselected border (`unselected_border_color`, else light grey) and only the chosen card is outlined in the accent. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- **Visible change on published paywalls:** in a `single_hero` section, the hero card's price (with no authored price colour) is drawn in the accent only while the hero is selected; once another plan is chosen it takes the ink readable on the page, as on Android. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).

### Fixed

- A paywall opened from a **Debug** build on a real iPhone no longer crashes with "Thread stack size exceeded". The paywall renderer's Debug stack use is less than half what it was. Release (App Store) builds were never affected, and nothing changes in how a paywall looks or behaves.
- A block whose object field arrives in the wrong shape (for example a button's `style` written as the string `"text"` instead of a Typography object) is drawn with that field ignored, as Android draws it. The block used to be dropped, so in a row of a filled button and a text button only the first button was drawn, and the second could not be seen or tapped. Applies to `style`, `base_style`, `title_style`, `subtitle_style`, `block_style`, `pressed_style`, `icon_ref`, `labels`, `entrance_animation` and `visibility_condition`, in onboarding steps, screens and in-app messages.
- A paywall `single_hero` plans section heroes the `is_default` plan (else the first) and offers a "More options" link to the other plans, as Android has since 1.0.67. iOS offered no way to the other plans.
- **An Ask-to-Buy purchase started from a paywall keeps its paywall when it is approved.** The approval arrives later
  through `Transaction.updates`, after the paywall's purchase call has returned, and was reported with
  `paywall_id: ""` and verified with no paywall or experiment, so its revenue was missing from the paywall's and the
  experiment's results. The paywall now records, durably, which paywall (and experiment and content version) left the
  purchase pending; the next first purchase of that product made after it, within 7 days, is reported with them and its
  `/billing/verify` carries `paywall_id` and `experiment_id`.
- **A purchase StoreKit cannot verify on the device is no longer lost.** A transaction StoreKit returned as
  unverified (`VerificationResult.unverified`, for example `invalidDeviceVerification`, which Apple's test store reports
  for some approved Ask to Buy purchases) was only logged, so a customer who had paid was never reported. Under
  `.storeKit2` the SDK now sends its signed transaction to `POST /billing/verify`, and grants nothing on the device
  alone. Verified by the server: a late purchase is reported once (`purchase_completed`, `onPurchaseCompleted`) and
  finished, and `purchase()` succeeds, without a second verify. Refused (4xx) or unreachable: nothing is reported, the
  transaction stays unfinished (StoreKit offers it again at the next launch, and the server is asked again), and a
  warning names the transaction and the reason. `restorePurchases()` still never restores such a transaction, and now
  logs a warning naming it.
- **A purchase approved while the SDK was not running is reported at the next start.** Under `.storeKit2` the SDK
  listened to `Transaction.updates` from `configure` on and never read `Transaction.unfinished`, so an Ask to Buy or
  interrupted purchase approved while the app was closed, or before `configure`, was reported only if StoreKit offered
  it to the listener again (Apple's test store did not). The SDK now reads the unfinished transactions once when it
  starts, after subscribing to `Transaction.updates`, and handles each exactly like an update: a new purchase is
  reported once (`purchase_completed`, `onPurchaseCompleted`) and finished; one already reported, and a renewal, are
  finished without a report; one StoreKit could not verify goes to the server check. Only transactions requested after the
  SDK first ran on the device are read (recorded under `appdna.billing.observer_first_start_ms_v1`): an older unfinished
  one, bought before the app included the SDK, is left untouched, as before. Under `.revenueCat` or Adapty
  nothing changes: the provider finishes its own transactions.
- A paywall legal line's `[label](appdna://restore)` link runs Restore Purchases when tapped, as a legal link with
  `"action": "restore"` does (any case, and `appdna://restore/` too). It opened as an address, which restored nothing.
  Every other link opens as before. No API change.
- An onboarding `image` block drawn `cover` (the default) on a step whose blocks are all in the CENTER zone reached both
  screen edges with square corners when its picture was wider than the step column at the block's `height`. It is now
  cropped to the step column and keeps its `corner_radius`, as on Android, in the console preview and in the top zone.
  An image authored `field_config.bleed_sides: true` still reaches both edges.
- An onboarding `image` with no `aspect_ratio` and no fixed size is as wide as the column and as tall as its picture at
  that width, up to its `height` (`height` is a maximum that keeps the picture's proportions). In
  a step whose blocks are all in the CENTER zone, iOS filled the whole `height` (an 8:1 banner at `height` 100 was 99
  points tall there, 41 in the top zone); it is now the same box in every zone, as Android and the console draw it.
- A `social_proof` app rating now draws its stars in the section's `star_color`, which the console has always set; the
  stars were a fixed amber.
- A paywall's pinned group stepped down twice when once was enough: when the plans (authored above the CTA) made the
  group too tall, the group's height measured just before the step was judged again after it, and a short trust line
  authored after the CTA left the pinned group too. Only a height measured on the current
  step's group counts now, as on Android and in the console preview.

## [1.0.95] — 2026-12-15

### Changed (source-breaking)
- CocoaPods on Xcode 27: an app did not build, because Xcode 27 refuses a pod target below iOS 15.0 ("The iOS
  Simulator deployment target 'IPHONEOS_DEPLOYMENT_TARGET' is set to 11.0, but the range of supported deployment target
  versions is 15.0 to 27.2.x") and some of the SDK's dependencies declare 9.0 to 14.0. The installation page has the
  `post_install` snippet that raises them. Swift Package Manager apps are not affected. No code change.
- **The paywall's Back button (`dismiss.back`) is its own action, not the close.** A Back tap emits `paywall_back`
  (no `paywall_close`), calls the new `AppDNAPaywallDelegate.onPaywallBack(paywallId:)` before `onPaywallDismissed`, and
  VoiceOver announces the chevron and arrow as "Back"; a text link is announced by its visible text. Shown on its own the paywall still closes; shown from an onboarding flow it returns
  the user to the step that opened it instead of taking the flow's `on_dismiss_target`. `DismissReason` gains a
  `.back` case (wire value `"back"`): **a `switch` over `DismissReason` with no `default` no longer compiles** until it
  handles `.back`. `onPaywallBack` has a default empty implementation, so existing delegates compile unchanged. The
  paywall's close control, including its `back_button` (chevron) style, is unchanged and still reports a close.

### Added
- Balanced title line breaks: an onboarding `heading` with `field_config.text_wrap: "balance"`, a survey whose `theme.text_wrap` is `"balance"` (its question titles) and an in-app message with `content.text_wrap: "balance"` (its title, every message type) wrap a two-line title close to equal length, so no word is left alone on the last line (`TextWrap` / `BalancedWrap`, shared with the paywall header). Unset is the standard wrap.
- `AppDNADeepLinkDelegate.shouldOpen(url:params:)` (optional, default `true`): veto a link before it is delivered, for
  every link. The native SDK never asked it before.
- Links to screens in your own app, the same on every surface. A push `deep_link` / URL, an in-app message
  "Open a screen in your app" CTA, an onboarding link or after-onboarding link, a paywall link or post-purchase link and
  an AppDNA screen's deep link now go to your `AppDNADeepLinkDelegate` first, with `appdna_source` (`push`,
  `in_app_message`, `onboarding`, `paywall`, `screen`) in `params`; with no delegate the system opens the link, so a link
  in your app's own URL scheme comes back into the app. Before, a push link went only to the delegate (lost without one)
  and every other surface only to the system. `deep_link_handled` carries the same `source`. A paywall's post-purchase
  link is unchanged when you set a paywall delegate (`onPostPurchaseDeepLink` only); with no paywall delegate it now
  goes through the deep-link delegate / system instead of being lost. It never goes to both. See Deep links → Opening
  screens in your app.
- A paywall CTA or restore control whose action is `link` opens `cta_url` / `restore_url` (it had no link to open).
- A button action `sign_in` ("Open app sign-in" in the console) for links such as "I already have an account": the SDK calls the new `AppDNAOnboardingDelegate.onSignInRequested(flowId:stepId:) async -> Bool` (default `false`). Answer `true` and the flow closes without `onOnboardingDismissed`; answer `false` and the SDK opens the in-flow sign-in step the button names (`action_value`), or ends the flow as a dismissal. Nothing on the step is checked or collected. Tracks `onboarding_sign_in_requested` (`outcome`: `host` / `step` / `dismissed`); a flow ended this way tracks `onboarding_flow_dismissed` with `reason: "sign_in"`. `SignInRequest.decodeBridgeReply` decodes a wrapper's reply (only `true` counts).
- In dark appearance, a paywall or onboarding step with no page background (drawn on the system page) gets a dark value only where an authored colour would not read on the system's dark page: text below 4.5:1 is lifted (hue kept), a button fill within 1.5:1 becomes a light button with a readable label, a vanishing border gets a visible one. Colours on their own fill and colours that already read are untouched; your own dark colours win; light appearance is unchanged.
- In-app messages in dark appearance draw a dark surface: a colour with no `content.dark` value gets a dark default (a light background becomes `#1C1C1E`, text that would not read becomes the readable light ink, a button that would vanish becomes `#F5F5F7`, a label that would not read on its button becomes the readable ink on it). A `content.dark` value still wins. A message whose background is already dark is unchanged; light appearance is unchanged.
- Content blocks inside an in-app message take their dark colours too: each block's own `dark` map is merged over it, then a colour that would not work on the dark message gets a derived one (near-neutral text becomes the matching light grey, coloured text keeps its hue and is lightened until it reads 4.5:1, a label is judged on its own fill, a light fill becomes `#2C2C2E`, an invisible stroke `#48484A`, a vanishing button `#F5F5F7`).
- An onboarding flow has a dark variant: in dark appearance every `dark` map in the flow (`settings.dark`, a step's `layout.dark`, any block, nested object or list item) is merged over its owner; `settings.dark.background` and a step's `layout.dark.background` are the dark page. The variant re-resolves when the appearance changes and keeps the step and the answers. A flow with no `dark` map draws as before.
- A paywall merges `layout.dark` over `layout` in dark appearance (`layout.dark.background` is the dark page), as it already did every `dark` map inside its drawn parts.
- An onboarding flow's `settings.content_padding` (the step's side inset) and `settings.block_spacing` (the gap between a zone's top-level blocks) are drawn when set; unset keeps the platform's own. A text field's `field_style.dark` colours draw in dark appearance.
- A paywall `promo_input` section draws its own look: `input_bg_color`, `input_border_color`, `input_text_color`, `input_placeholder_color`, `input_border_width`, `input_font_size`, `button_bg`, `button_text_color`, `button_font_size`, `button_font_weight`, with dark values through the section's `config.dark`; unset keeps today's field, each ink read off its own fill.
- A survey's free-text field draws the theme's `input_*` keys (fill, border, border width, focus border, text, placeholder, corner radius), in light and in the dark theme; unset keeps today's field.

- A `segmented_toggle` plans section can set `segment_contents: "full"`. Each segment is then a card holding the plan's name, its struck-through original price, its price, its trial and its savings (with `show_savings`) and its subtitle (with `show_plan_subtitles`), as the console preview draws it, and no price line is drawn under the control. Unset keeps the plan names with the selected price under them. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).

### Fixed
- **No crash in the background without a registered upload task.** An app that lists `ai.appdna.sdk.eventUpload` in
  `BGTaskSchedulerPermittedIdentifiers` and never calls `AppDNA.registerBackgroundTasks()` could crash when it went to the
  background with events queued. The SDK now asks iOS for a background upload only after iOS accepted the registration.
  A registration iOS refuses, or answers with an exception, is logged with its reason and changes nothing else. Queued
  events are sent the next time the app is open. Versions 1.0.38 to 1.0.94 have this, from comparing the code of the
  released versions; on those, call `registerBackgroundTasks()` at launch or remove the identifier.
- A `segmented_toggle` with `segment_contents: "full"`: an unselected segment's unauthored savings and trial lines are read off the control's track, as a plan card's are, so they reach 4.5:1 there; the savings line was `#22C55E` on any track (2.3:1 on a light one) and the trial line the plain accent.
- A paywall `image` section's `aspect_ratio` (`16:9`, `4:3`, `1:1`) is drawn: the box keeps the ratio and `height` (240 when unset) is a maximum, centred, as the console previews it. It was ignored, so every phone drew a column-wide band at the height. A `bleed` image, a `bleed_top` hero and a phone frame are unchanged. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- An onboarding `image` with both an `aspect_ratio` and a `height` keeps its ratio, with the height as a maximum (200 when unset): the box is `min(column, height × ratio)` wide, `width / ratio` tall, and centred. A `1:1` image with `height` 120 was drawn column-wide and 120 tall; it is a 120 square. The loading placeholder takes the same box. A set `element_width` caps the width with the ratio kept (120 wide + `16:9` + height 120 is 120 × 67.5); an `image_frame` keeps its own sizing. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A block with an `element_width` / `element_height` in points draws its `block_style` box over the whole sized box: the background, border and padding fill the size, as the console draws it. A 160 × 160 text tile with a background was drawn 160 wide and only as tall as its text, centred in the size. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A background gradient on an onboarding step, a survey or a styled container draws each colour at its stop's `position` (a percentage), as the console preview does; the positions were ignored and the colours spread evenly, so a hard edge at 62% was a blend. A stop with no position still takes the even spread. The paywall page gradient already did this. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A `carousel_cards` paywall card fills its page (80% of the column) and the next card starts `card_gap` after it, 12 points when unset, as on Android and in the console preview. Each card was inset 8 points on both sides, so it was 16 points narrower, a `name_row` card started 8 points off the column's edge, and the space between cards was `card_gap` + 16; a stacked carousel ignored `card_gap`, and its border was drawn half outside the card. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- A paywall `image` section draws its authored `image_fit`: `contain` draws the whole picture, centred, in a box that hugs it at the column width up to the section's `height`; `fill` stretches it; `none` draws it at its own size. It always filled and cropped, so a short strip authored `contain` (a row of rating stars 16 high) was blown up to the column width and only the middle slice of each star showed. `cover` and unset draw as before. Android already honours it; fixture `dto_parsing/paywall_image_fit` now runs on iOS too.

### Changed
- **Some published designs look different after this update, with no republish.** (1) A background gradient on an onboarding step, a survey or a styled container whose stops are not evenly spaced: its colours move to the positions you authored. (2) A paywall button with no `cta_height` is 56 points tall (it was about 52), and its label is bold when no `cta_font_weight` is set (it was semibold). (3) `carousel_cards` plan cards are 16 points wider and sit `card_gap` apart (12 when unset); the space between them was 16 points more. Open those screens once before you release your app. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall) and [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- **Visible change on live paywalls:** a paywall CTA label whose `cta_font_weight` is not set now draws **bold (700)**, as the console preview always showed it. It was semibold (600). Every live paywall with an unauthored CTA weight looks bolder once this release ships; set `cta_font_weight: semibold` to keep the old look. The promo-code Apply button is unchanged.
- **Visible change on live paywalls:** a paywall CTA button with no `cta_height` is now **56 points tall**, as the console preview draws it and Android already drew it. It was 16 points of padding around the label, about 52. A paywall with no `cta` section draws its root CTA at `cta.height`, else 56 (was 52). A label taller than that still grows the button. Set `cta_height: 52` to keep the old size. The sticky footer's button is unchanged (52). See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- An unauthored trial line (`trial_text_color` unset) whose accent is below WCAG AA on a light card is drawn in that accent darkened just enough to reach 4.5:1. A dark card, an accent that already reads and an authored colour look the same as before. Android's default `vertical_stack` card ignored an authored `trial_text_color` and now takes it. Shared fixture `dto_parsing/plan_offer_colours`.
- An unauthored savings line (`savings_text_color` unset) is drawn in a green that reads at WCAG AA on the plan's card. It was always `#22C55E`, which is 2.3:1 on white, so an unselected plan's "Save 53%" was hard to read on a light paywall. Now `#22C55E` stays wherever it reads (every dark card, so those paywalls look the same); otherwise the paywall accent is used where it reads, else the dark green `#166534`. The accordion and Android's default `vertical_stack` card used to ignore an authored `savings_text_color` and now take it. The console preview draws an unselected plan's savings line in this colour too, as the SDKs do; on `vertical_stack` and card layouts it used the card's text colour. Shared fixture `dto_parsing/plan_offer_colours`.
- An onboarding nav row that shows only a logo (no back control, no ✕, no accessory) is as tall as a row with a control (44 pt), so the step's content starts below it, as on Android and in the console; the row was 0 tall, so the logo straddled the status bar's foot and the content started right under it. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A paywall value stored with the wrong type (a word where a size goes, a number where a flag or a glyph name goes, a plain value where a style object goes) is read as unset, so that setting takes its default, as on Android. Before, one such value in a section's settings dropped the section, and one in `dismiss`, `layout.scroll_cue` or a root `sections` entry dropped the whole paywall. Each value read this way is reported through `onConfigurationIssue`. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- `onMessageAction` and `onOnboardingCompleted` are called once the SDK's screen is gone: a message's CTA closes the message first, then calls `onMessageAction` (then `onMessageDismissed`); a finished flow closes first, then calls `onOnboardingCompleted` (then opens its `link_on_complete`). A view controller the app presents from either callback opens over its own screen and stays up; before, it was presented on the closing screen and could close with it. The completion event and the saved answers are unchanged and still come first. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding) and [In-app messages](https://docs.appdna.ai/sdks/ios/in-app-messages).
- A paywall plan card's unstyled fills are resolved by one shared rule (`PlanCardTile`) that Android and the console now follow too; nothing iOS draws changes.
- A paywall section's container (`style.container`) and its element styles (`style.elements`) that name no `corner_radius` are clipped to their `border.radius`, as the console preview draws them, on a paywall whose document carries `render_revision` 1 or later (the console writes it on every publish). The console has written it since December 2026: a paywall published since then takes the new corners with this SDK, with no republish; one published before carries none and keeps its square corners until it is published again. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- An onboarding `image` block whose picture has not arrived draws a subtle shimmer at the block's own size (its authored height, or its aspect ratio capped by that height), as Android and the console do; with Reduce Motion on the fill stays still. If the picture fails to load the block draws nothing and keeps its size, so the step below it does not move. It was a spinner while loading and a grey 120 pt box with a photo glyph after a failure. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A `segmented_toggle`'s selected-plan price is drawn in the ink readable on the page, as the period beside it and the console draw it, instead of the system text colour, which follows the phone's appearance.
- A paywall header image authored `image_alignment: leading` (or `trailing`) sits at that edge of the column; in the scrolling paywall body it was still drawn centred. No API change.
- A `swipe_down` paywall's grab handle is drawn at the top centre, as on Android and in the console; it was drawn in the top-right corner. No API change.
- Unauthored paywall text whose element also carries a text style (a size, weight or colour, but no `line_height`) is drawn on the console's line for its role, as unstyled text already was; the style used to reset the line spacing, so a two-line styled features row drew its lines at the font's natural ~1.19 x size instead of the console's 20/14. No API change.
- A paywall `spacer` section is the whole gap, as the console draws it: no `layout.spacing` below it, nor below the section right above it (a header still pads its own spacing). No API change.
- A block sized in points keeps its `block_style` top margin outside that size (and its bottom margin too, unless the height is fixed), as the console draws it; an `image` with a px width above 40 and a `height` is a fixed box of that size, cropped to fill unless `image_fit` says otherwise. No API change.
- `answer_contains` on a multi-select answer is true when the chosen list holds the value (or the option id that names it), as Android does; the list read as text was empty, so every such rule fell through. No API change.
- An authored `line_height` puts lines exactly `line_height x size` apart, as the console and Android draw them; iOS used to add `(line_height - 1) x size` on top of the font's natural line, about 0.19 x size too much per line. A paywall header title authored tighter than its font's natural line is drawn at the authored pitch; other text below natural draws at natural. No API change.
- An `icon_style: outline` icon-disc paywall timeline draws Lucide's own outline glyph for a Lucide icon name, as the console does; a name Lucide lacks keeps the outlined SF Symbol.
- A launch with a config cached by an earlier session builds its managers on that cache at `configure()`, as Android does, so `present*` works at once instead of waiting for the bootstrap (up to its 15 s limit offline or on a slow network). `onReady` is unchanged: it fires once, when the bootstrap request completes. See [Quickstart](https://docs.appdna.ai/sdks/ios/quickstart).
- A paywall's scroll body is the column's full width, so a header image authored `image_alignment: leading` (or `trailing`) sits at that edge; on a page of content-sized sections the body was a narrow centred column and the image stayed centred.
- A `swipe_down` paywall draws its grab handle unless `dismiss.show_grab_handle` is `false`; unset keeps it on. The dismiss style is matched trimmed and case-insensitive.
- A frosted row (`blur_background`) is drawn once, by the row, with its corner radius and edge bleed, so a bottom sheet reaches the screen edges with a rounded top; it was drawn inset with square corners. A container style without a corner radius no longer clips its content.
- An icon-disc paywall timeline sets each step subtitle at the body line height (1.5 x its size), as the console and Android draw it; steps with two-line subtitles were ~10-15pt shorter.
- A paywall plan card with `price_layout: trailing_stacked` tops its price out with the plan's name, as the console and Android draw it; it was centred against a two-line name.
- A paywall `carousel_cards` card is 80% of the column (at least 200pt, never wider), so the next plan peeks at the edge, as the console previews it; a `carousel_card_layout: name_row` card rests on the leading edge, any other in the middle. Page dots draw only when the section authors `show_page_dots: true`; they drew under every carousel.
- A paywall `image` section draws its picture as its `image_fit` says, as the console does: `contain` whole and centred in its `height`, `fill` stretched, `cover` (the default) cropped. Every section was cropped, so a `contain` picture was blown up.
- A step leaves no gap above a `spacer` or a `divider`, as the console preview draws it; every other block keeps its 12pt. Each spacer and step-level divider stood 12pt lower than in the console. Live flows with spacers move up by 12pt per spacer. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `date_wheel_picker`'s day and month columns loop, as its hour and minute columns do: at 1 January 31 sits above the 1st and December above January. The year column still stops at its ends. While the wheel still shows the date it opened on, it stores `<field_id>_untouched: true` beside the answer, and a button gated on it (`cta_dependencies`) stays inactive until the user moves the wheel. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A `block_style` with no `border_radius` no longer clips its content, as in the console, so a badge that overhangs a group of stacks draws whole. A style with a radius still clips to its corners.
- A page-sheet step whose background is a `cover` picture starts the sheet `top_inset` below the safe area, over its backdrop colour; the enlarged picture pulled the sheet up under the status bar.
- A `divider` that is a row's child sits flush under the child before it, as the console draws it, and keeps its bottom margin. A grouped list's rows were 16pt further apart, with a blank band under its header.
- A `rating` block's stars are drawn as the console draws them: `star_size` squares 4pt apart with the console's star outline. The SF Symbol at a `star_size` font came out about 25% wider. A block's `horizontal_align: leading` / `trailing` (also `start` / `end`) places it like `left` / `right`; those spellings centred it.
- A stacked select option whose centred title wraps centres every line; the lines after the first started at the left.
- A paywall legal or consent line whose links carry no other emphasis underlines those links, as Android and the console do; `link_underline: false` still draws them plain. Before, that line never underlined its links on iOS. No new key. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- A negative margin no longer pulls a paywall section's text onto the text above it: any section that carries text, not only a header, is lowered just enough that the two do not touch. A negative margin still pulls content over an image, video, Lottie, Rive, spacer or divider, so a title over a hero image keeps its overlap. No new key.
- A paywall header drawn right under another header is lowered just enough that its title never draws on the one above: a `-60` bottom margin over a `0` top margin put the second title over the first. Shapes that already clear (a `-40` top margin cancelling the 40) are unchanged. No new key.
- An onboarding `input_password`'s show / hide eye is Lucide's `Eye` / `EyeOff` drawn as strokes (stroke 1.75), as the console draws it, instead of SF's `eye` / `eye.slash`; unset `reveal_icon_size` draws it at the console's 22 pt. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A content-sized `text` in a horizontal row is as wide as its text, as in the console, so `row_distribution: center` centres a text + button group; a right-aligned text took the row's slack and pushed the group to the right edge.
- A `text` button is drawn as a bare label with no side padding, as the console draws it; an auto-width text button in a row sat ~20pt further from the text beside it.
- A Lucide icon in an onboarding, message or screen content block is drawn from Lucide's own vector paths, as the console draws it (strokes, round caps), instead of the nearest SF Symbol; the toggle, eye and pencil had no faithful SF twin. `bar-chart-2` is an outline too. Names the console draws solid (including `bar-chart`) keep their filled symbol.
- A `stack` authored `alignment: top_leading` (or `bottom_leading`, `top_trailing`, `bottom_trailing`) places its children there; those spellings fell through to the centre, so a corner badge at the top of a card sat low.
- While the keyboard is up, a step's scrolling content gains room under it, so a button in the content that the keyboard covers can be scrolled above it; the content still does not move on its own when a field is focused.
- A styled row whose background bleeds to the top or bottom edge (`background_bleed_top/_bottom`) grows its fill to the edge and keeps its children in place; the row was moved instead, so a bottom-zone sheet dropped its content into the home-indicator area.
- **The default measurement ruler looks different after this update, with no republish.** It is drawn as the console draws it: its band max(56, a major tick (+16 with numbers), the needle) tall, every tick on one foot with the numbers in a row below it, the needle from the band's top, and the selected tick centred under the needle. With numbers on, a needle with no `needle_height` stops at the ticks' foot, clear of the number. The short ticks floated beside the middle of the long ones, the columns under a number were wider than the others, and the selected tick drew beside the needle.
- A grid select's `option_height` is the tile's whole height, as the console draws it; tiles drew 20pt taller.
- A form field label draws an authored `field_style.label_font_weight`; it drew medium whatever was authored. Unset is unchanged (medium).
- A link written `[**Label**](url)` in rich text or an agreement's consent draws its label bold (and `*italic*` italic), as Android and the console do; it drew regular.
- A Lucide icon in an onboarding, message or screen content block draws its outline symbol, as the console does, except the names the console draws solid; it drew the filled symbol.
- A gated button with no inactive colour fades as one picture, so its white label stays white; the label was blended to light grey over the faded face.
- The Apple mark in a social login button takes the label colour (white on the black button); it drew in the system tint, blue.
- A select option's `trailing_flush` picture is cropped to its row; a picture taller than the row ran into the next one.
- The Lucide names `pencil` and `arrow-up-right` draw their icon on iOS instead of a question mark.
- An onboarding `spacer` with a `block_style` fill or border draws its box as wide as its slot, as Android and the console do; in a column it drew nothing. A spacer without one is unchanged.
- An image with `bleed_top` as a paywall's first section reaches the top edge through the status bar; it stopped below the status bar.
- A `stack` with no children and a `block_style` draws its own box (its background, over its `height`), as Android does; it drew nothing.
- The named icon `fire` (a paywall badge, feature or timeline icon) draws an outline flame, as the console does, instead of the colour emoji. An icon given as `{ library: "emoji", name: "fire" }`, or a literal 🔥, still draws the emoji.
- A paywall's scrolling body stops at the pinned group's top edge, as Android and the console draw it: it used to scroll under the group and show through a translucent `pinned_fade_color` or on an image / video page. A `cta` section's new `pinned_overlays_body: true` keeps the body running under the group, seen through its backdrop (the panel, the fade colour, else the page's solid colour).
- A line chart's series badge pill (`series_badge_text`) draws its text in the readable ink for its fill: dark on a light series `color`, white on a dark one. It was always white, so a light series colour hid the text. No new key.
- A force-choice paywall (`dismiss.allowed: false`, no `delay_seconds`) with `style: text_link` no longer draws the "No thanks" link; Android never did.
- An onboarding back glyph authored as a leftwards arrow (`settings.back_button_style.icon`: `←` or `⟵`) is drawn as a line arrow `icon_size` wide, the same shape on iOS, Android and the console, instead of the font's arrow character, whose width is the font's own.

### Added
- Dark mode colours for onboarding flows and paywalls. `settings.dark` (`progress_color`, `progress_track_color`) colours
  a flow's progress bar on a device in dark appearance; on a paywall, a `dark` map beside the light colours it pairs
  (`cta.style.dark`, a section's `config.dark`, a section's `config.cta.style.dark`) is written over them in dark
  appearance. Keys left out keep their light colours; a surface without `dark` draws as before. Store prices fill in the
  same way in both appearances. Shared fixture `dto_parsing/design_system_dark_surfaces`.
- A plan takes its own price weight on its card: `price_font_weight` (`regular`, `medium`, `semibold`, `bold`), winning over the section's `elements.price` weight. Unset keeps today's price.
- A plan takes its own price weight on its card: `price_font_weight` (`regular`, `medium`, `semibold`, `bold`), winning over the section's `elements.price` weight. Unset keeps today's price.
- A `cta` section's pinned panel takes `pinned_panel_top_inset` (0-40): the space between the panel's top edge and the first pinned row. Unset keeps 20.
- A `stacked_pair` chart takes `value_font_weight` (the big figures' weight, 100-900) and `average_line_style` (`dashed` or `dotted`: circular 1.5pt dots). Unset keeps semibold figures and the dashed line.
- A paywall's close / back control can sit on a rounded square (`dismiss.glyph_background: rounded_square`, `glyph_corner_radius` 0-24, default 10) in an authored fill (`glyph_bg_color`, also for the disc); a `cta` section's button takes a shadow or glow (`button_shadow_color`, `button_shadow_blur`, `button_shadow_x`, `button_shadow_y`, the onboarding button's keys); a `header` section's `top_inset` (0-120) replaces its space above the title. Unset keeps today's disc, no shadow and 40.
- An onboarding `input_slider` headline's stop can be an image (`stop_icons` entry `{ image_url }`, drawn at the stop size as authored) and the other stops' opacity is authorable (`stop_icon_inactive_opacity`, 0-1). Unset keeps today's icons at 35%.
- A line chart's comparison fill takes `compare_fill: above_baseline`: it fills only where the second line rises above its first value, between the line and that value's level. Other values are unchanged.
- A line chart (onboarding / message block, paywall section) takes a comparison fill (`compare_fill` `below` / `above`, `compare_fill_opacity`), a caption offset for the second line (`compare_label_offset_x` / `_y`) and a series badge at the plot's bottom-left (`series_badge_text` pill, `series_badge_image_url` logo). Unset keeps today's chart.
- A `chart` takes `field_config.grid_top_value`: with `show_grid`, its top guide line sits at that value's level and the middle one halfway from it to the bottom. Unset keeps the guide lines at the plot's top, middle and bottom.
- A paywall `cta` section's footer note chip takes a help glyph after it: `footer_note_help_icon` (e.g. `help-circle`, now a paywall icon name), `footer_note_help_color`, and `footer_note_help_url`, which a tap opens as a link. Unset draws no glyph.
- A paywall `cta` section with a consent checkbox takes `consent_gap` (0-40): the space between the consent row and the button. Unset keeps the group's spacing (`restore_gap`, default 8).
- A paywall `timeline` with `marker_style: icon_disc` takes `step_gap` (0-48): the space under each step, and `items[].icon_border_color` with `disc_border_width` (0.5-4, default 1): a thin ring inside that item's disc. Unset keeps today's 18 (10 compact) and no ring.
- A paywall `guarantee` section takes `guarantee_layout: "inline"`: one centred row, the icon at `font_size` + 4 in `icon_color` (else the accent) then the text at `font_size` (8-40, default 13) in `text_color`, no capsule. Unset keeps today's icon above a tinted capsule.
- A `chart` with `chart_type: "stacked_pair"` (paywall section, onboarding and message block) takes `panels_joined` (one card behind both panels and a divider down the middle), `divider_color`, and `title_font_weights` ([line 1, line 2], 100-900) so a title can be a light label over a bold name. Unset keeps two cards, no divider and medium titles.
- An onboarding `input_password`'s show / hide eye takes `field_config.reveal_icon_color` (hex) and `reveal_icon_size` (12-40 pt, the icon's box). Unset keeps today's eye. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A paywall `segmented_toggle` capsule control takes `segmented_font_weight` (`regular`, `medium`, `semibold`, `bold`): every plan name at that weight. Unset keeps the selected name semibold and the others medium.
- A paywall `timeline` with `marker_style: icon_disc` takes `icon_style: outline`: each disc glyph drawn as its outline symbol. Unset keeps today's filled glyphs. A `cta` section's footer note chip takes the same choice as `footer_note_icon_style`.
- A paywall `timeline` with `marker_style: icon_disc` takes `item_subtitle_font_size` (10-24): each step's body size. Unset keeps 14.
- A measurement `wheel_picker` ruler takes `field_config.ruler_fill_color`: the ruler's band is shaded from its leading edge to the needle in that colour, behind the ticks. Unset or blank keeps today's unshaded ruler.
- A measurement `wheel_picker` ruler takes its tick geometry and unit weight: `field_config.tick_width`, `tick_height`, `major_tick_height`, `tick_spacing` (points) and `unit_font_weight` (100-900). Unset keeps today's 2-point ticks 18 / 32 long, the platform's spacing and a medium unit. `major_tick_interval` is now also honoured by the console preview.
- A measurement `wheel_picker` ruler takes its centre needle's width and length: `field_config.needle_width` (0.5-12) and `needle_height` (1-200), in points. Unset keeps today's 2 x 46 needle; a needle longer than the 84-point ruler grows it so it spans the band.
- Each onboarding `social_login` provider takes `icon_size` (10–48 points; a number or numeric string) for its glyph: the brand mark, envelope, letter fallback or custom `icon_url`. Unset keeps today's sizes.
- An onboarding `input_slider` headline takes `field_config.stop_icon_size` (16–72 points; unset 32) for each stop's glyph box and `slider_track_inset` (0–80; unset 0) to inset the track from each side.
- A `date_wheel_picker`'s selection band takes `field_config.wheel_band_color`, drawn as authored with its own alpha. Unset keeps today's band: the highlight colour at 10%.
- An onboarding orbiting-icons loader takes `field_config.progress_line_gap` (20-120), the space between its progress line and the orbit, so its caption can sit closer to the orbit than the line does. Unset keeps today's 20.
- A date wheel can draw the row in its band larger than its neighbours (`field_config.wheel_selected_font_size`) and squash the rows of a curved wheel only vertically (`field_config.wheel_row_scale: "vertical"`), so its edge rows keep their width instead of shrinking to dots. Unset keeps today's wheel.
- A paywall `timeline` section with `marker_style: icon_disc` takes `connector_tail` (0-120): the rail continues that far below the last disc, fading from its last colour to transparent. Unset keeps the rail ending at the last disc.
- A segmented `progress_bar` takes `field_config.segment_weights`: one weight per segment, each segment's width in proportion to it (the count follows the list); a proportional fill runs over the weighted track. Unset keeps `total_segments` equal segments.
- A measurement `wheel_picker` ruler takes `field_config.major_tick_color`: its major ticks (every `major_tick_interval`) in that colour. Unset or blank keeps every tick in `tick_color`.
- Each onboarding `social_login` provider takes `icon_spacing` (0–40 points; a number or numeric string): the space between its glyph and its label. Unset keeps today's space.
- A headline `input_slider` takes its thumb's size (`field_config.slider_thumb_size`, 12–48 points) and drop shadow (`slider_thumb_shadow_color`, `_blur`, `_x`, `_y`). Unset keeps today's thumb.
- A paywall icon-disc `timeline` takes `title_inline: true` (each title and subtitle as one paragraph), and a stacked `plans` section takes `strikethrough_position: before_subtitle` (the struck original price leads the subtitle line instead of sitting with the price). Unset keeps both as today.
- A plan takes its own name type on a `vertical_stack` card: `label_color`, `label_font_size` (8-48) and `label_font_weight` (`regular`, `medium`, `semibold`, `bold`), each winning over the section's `elements.label` style and the selected / unselected text colour. Unset keeps today's name.
- A `segmented_toggle` plans section with `segmented_width: hug` takes `segmented_padding` (4-32): the space on each side of a plan name in its capsule control, which sets the control's width. Unset keeps 18; a `fill` control and the native control are not affected.
- An onboarding `input_select` takes `field_config.display_style: "wheel"`: a single-choice question on a spinning wheel of its option labels (a centre band, the rows above and below fading), with the placeholder as its "nothing chosen" first row. `wheel_visible_rows`, `wheel_row_height`, `wheel_font_size` and `wheel_band_color` style it. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `calendar_month` takes its type in `field_config`: `weekday_format` (`letter`, `short`, `short_upper`), `weekday_font_size`, `day_font_size`, `month_label_font_size`, `month_label_font_weight` and `month_label_chevron` (a › after the month heading). Unset keeps today's look. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A grid onboarding `input_select` tile taller than its content takes `field_config.grid_cell_vertical_alignment` (`top`, `center`, `bottom`) to place its image and label up and down the tile. Unset is `center`, as iOS has always drawn it; Android and the console used to pin the content to the top, and now centre it too. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding step takes `progress_override` (0-1, at the step root, in `layout` or `config`): the `continuous_bar` progress bar is drawn that full on the step instead of by the step count (a "Step 8 of 8" step draws a full bar though more steps follow). Unset keeps the count. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `button` takes `field_config.button_underline: true`, which underlines its label (never its icon) on every variant: a link-style "Log in" or "Why do we ask?". Unset keeps today's look. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `button` takes a drop shadow on its own shape: `field_config.button_shadow_color` (hex, `#RRGGBBAA` for a translucent one) turns it on, with `button_shadow_blur` (0-40, default 8) and `button_shadow_x` / `button_shadow_y` (-20 to 20, defaults 0 / 2); active and inactive alike, never on a `text` button. Unset keeps today's look. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A consent-gated paywall CTA takes `cta_disabled_bg_color` and `cta_disabled_text_color` on the `cta` section: while the unticked box gates it, the button's face and label draw in them at full strength (either alone), instead of fading its own colours; ticking restores the enabled look. Unset keeps the fade. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- Any onboarding block takes `field_config.rotation` (degrees, -45 to 45): it is drawn turned about its centre without moving its neighbours. A child of a `stack` takes `field_config.stack_offset_x` / `stack_offset_y`, a nudge from its place that may reach past the stack's edge (a face popping out of a tilted card's corner). Unset keeps today's look. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A child of an onboarding `stack` takes `field_config.stack_align` (one of nine places, `top_left` to `bottom_right`), which wins over the stack's `alignment` for that child only: a tag top-left, a caption bottom-left and a lock icon in the centre of one card. Unset keeps the stack's alignment. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `timeline` block can draw every item on its own card joined by the connector (`field_config.item_card_color`, `item_card_radius`, `current_card_border_color`), with an item's `icon` in its disc and the connector below a completed item in `completed_color`; `field_config.line_width` sets the connector's thickness. Unset keeps the dots-and-line timeline. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `carousel` block takes `field_config.peek` (points of the next page shown at the trailing edge), `spacing` (the gap between pages) and `show_indicators: false` (no dots); unset keeps one full-width page with dots. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An onboarding `row` with a fill, border or blur takes `field_config.row_padding` (0-48) for its inner inset; set, the children are clipped to its corners so a filled child (a header band) runs flush to the card's edge (unset keeps 12 inside a border, else 0).
- An onboarding select's round radio takes `field_config.radio_size` (diameter, default 22) and `field_config.radio_stroke_width` (default 2), drawn in `radio_border_color` once either is set (unset keeps today's radio).
- An onboarding stacked select takes `field_config.option_indicator_gap` (points, 0–40), the space between the radio or checkbox and the rest of its row; unset keeps the row's spacing.
- An onboarding `agreement` takes `field_config.checkbox_corner_radius` (points, 0–11; unset 6, `0` a square box) and `field_config.agreement_font_size` (points, 10–24) for its consent text; unset keeps today's look.
- An onboarding `date_wheel_picker` takes `field_config.wheel_selected_font_weight` (100–900) for the row in its band; unset keeps it bold.
- An onboarding `rating`'s stars and label line up on the side its `horizontal_align` names (`left` / `right`), inside the block too; they were always centred within it. Unset keeps them centred.
- An onboarding select's unselected disc (`radio_unselected_fill_color`) takes `radio_size` when it is set, matching the selected ring; it was a fixed 22. Unset keeps 22.
- An onboarding step takes `content_on_nav_row: true`: its content starts at the top of the chrome rows, which are drawn over it, so a title can sit beside the back chevron. Unset keeps the content below the chrome.
- A segmented onboarding `progress_bar` takes `field_config.segment_fill: "proportional"`, which fills the segments to `progress_value` (else `filled_segments / total_segments`) so the fill can end part-way through a segment, and `field_config.segment_track_shape: "capsule"`, which rounds only the bar's outer ends; unset keeps whole segments, each rounded by `corner_radius`.
- Each onboarding `social_login` provider takes `font_weight` (100–900, rounded to the nearest 100; a number or numeric string) for its label; unset keeps semibold (600).
- An onboarding nav-row icon button (`nav_accessory` with `type: icon`) takes `button_size` (the circle's diameter, 16–64, default 32) and `border_width` (the ring's weight, 0.5–6, default 1.5). Unset draws the same 32 / 1.5 button as before.
- An onboarding flow takes `settings.nav_divider` (`color`, `thickness` 0.25–8, default 1): a hairline across the full width at the foot of the chrome, in no height. A step's own `nav_divider` replaces it and `{ "hidden": true }` removes it there. Unset draws no line.
- An onboarding step takes `bottom_zone_floats: true`: its bottom zone (the pinned CTA) floats over the scrolling content, which runs on under it, with an optional `bottom_zone_fade` (`color`, `height` 0–300, default 48) behind it. Unset keeps the content ending above the zone.
- An onboarding `date_wheel_picker` takes `field_config.wheel_band_shape: "capsule"` (a capsule selection band) and `field_config.wheel_column_layout: "packed"` with `field_config.wheel_column_gap` (0–80, default 24), which sizes each column to its widest value and centres them; unset keeps the radius-8 band and even columns.
- An onboarding `date_wheel_picker` takes `field_config.wheel_row_height` (24–60, the row pitch) and `field_config.wheel_row_angle` (0–30 degrees per row), which bends the rows round a drum so they bunch up and shrink away from the band; unset keeps the flat wheel.
- An onboarding `date_wheel_picker` takes `field_config.wheel_column_order` (`dmy`, `mdy` or `ymd`) to fix the order of its day, month and year columns, and `field_config.wheel_month_format: "full"` to name the months in full (unset keeps the locale's order and the short names).
- A paywall `cta` section takes `pinned_fade_color` and `pinned_fade_height` (16–200, default 64): the pinned group sits on that colour and the scrolling content fades into it above the group. An authored `pinned_panel_color` wins; unset keeps today's backdrop.
- A paywall consent checkbox's ring takes `consent_checkbox_border_color` (the unticked ring's colour) and `consent_checkbox_border_width` (1–4, default 1.5, both states). Unset keeps the thin ring in the text colour at 50%.
- A paywall consent checkbox takes `consent_checkbox_shape` (`square` · `circle`), `consent_checkbox_size` (16–40, default 22) and `consent_dims_cta: false`, which draws the CTA it gates at full strength while it stays gated. Unset keeps the rounded square and the faded button.
- A paywall close (or back) control takes `dismiss.glyph_background` (`disc` · `ring` · `none`: the filled circle, an outline circle in the glyph's colour, or the bare glyph) and `dismiss.glyph` (`x` · `ellipsis`). Unset keeps the filled circle and the cross.
- A paywall `cta` section's button takes `cta_height` (36–80): the face's height, clamped (a chunky edge adds below it; a second line inside makes it a minimum). Unset keeps today's height.
- A paywall `cta` section's button can have pointed ends: `cta_shape: "pointed"` draws a hexagon, each end a point at half its height, 14 points in (unset keeps the rounded button). A gradient and a `border_bottom_width` edge follow the outline.
- A paywall `text_link` dismiss takes `dismiss.font_weight` (`normal` · `medium` · `semibold` · `bold`; unset normal), and a `cta` section's extra button takes `font_weight` (unset: medium for `text`, semibold for `filled`): a bold "NO THANKS".
- A paywall `cta` section's button takes the onboarding button's chunky "3D" bottom edge: `border_bottom_width` (0–16) and `border_bottom_color` (unset: the fill darkened 20%). A disabled button draws it flat, in its fill.
- A paywall CTA's second line can sit under the button, outside it: `cta_subtitle_position: "below"` on the `cta` and `sticky_footer` sections (unset keeps it inside the button), inked off the page at 60% unless `cta_subtitle_color` is set.
- A paywall `image` section takes `bleed_top: true`: as the first section of a full-screen paywall it runs up under the status bar to the top edge (no band above it), growing by the top padding and the status bar so its foot stays put. Unset keeps it below the status bar.
- A paywall `header` section takes a tier badge: `badge_text` draws a filled pill wordmark above the title (`badge_position` `top_left` / `top_center` / `top_right`) or after it (`inline`), with `badge_text_color`, `badge_bg_color` / `badge_gradient`, `badge_font_size`, `badge_italic` and `badge_gap` (unset draws no badge).
- A paywall `image` section takes `image_frame: "phone"`: the image is drawn as a phone's screen inside a device frame (`image_frame_width` % of the column, default 80; bezel `image_frame_color`, default #111111), cut off at the section's foot (unset keeps the flat image).
- A paywall `features` section takes `layout_type: "centered"`: every row is centred in the section, its icon beside centre-aligned text (unset keeps the leading list).
- A `segmented_toggle` plans section takes `segmented_height` (24-64) and `segmented_font_size` (10-24) to size its capsule control. Unset keeps today's size; the native control is not resized.
- Plan cards (`vertical_stack`) and `grouped_list` rows take the selection indicator's look: `radio_style: "dot"` draws a radio (a ring with a centre dot), `radio_unselected_style: "filled"` draws the unselected circle as a filled disc, and `radio_size` (12-48) sizes it, a check disc included. Unset keeps today's circle.
- Onboarding `rich_text`, a `heading` with a colour run and an `agreement`'s copy take `field_config.link_underline: false` to draw their markdown links in the link colour with no underline (unset keeps them underlined; `++text++` still underlines); a paywall `legal` section takes `link_underline: false` for its links the same way.
- An onboarding `input_password` block takes `field_config.show_reveal_toggle: false` to draw no show / hide toggle (unset keeps it).
- A `chart` (paywall section, onboarding and message block) takes `chart_type: "stacked_pair"`: a before / after pair of panels on one scale, each a title, a caption, a big figure, an optional dashed average and per-day stacked bars (`panels`, `segment_colors`, `title_color`, `value_color`, `panel_color`, `average_color`).
- A paywall can turn off its overflow scroll cue with `layout.scroll_cue: false` (unset keeps the cue).
- Plan cards (`vertical_stack`) and `grouped_list` rows take `radio_position` (`leading` puts the selection circle
  before the plan's text, `none` draws none; `trailing` stays the default) and `radio_color` / `radio_unselected_color`.
- `badge_position: trailing` draws a plan's badge in its name row at the trailing edge, inside the card.
- The console can now author a `text_link` dismiss's words (`dismiss.text`, "No thanks" when unset), which the SDK
  already drew; it is trimmed, and a blank value falls back to "No thanks".
- `carousel_cards` takes `carousel_card_layout: name_row`: the plan's image beside a large name and its description,
  left-aligned, with no price line or selection circle.
- A `minimal` testimonial takes `author_bg_color`: the author's name on a capsule of that colour, without the dash.
- A `social_login` block can draw its providers as round icon-only buttons in one row (`field_config.provider_layout: "icon_row"`, `icon_button_size`). See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A button with `cta_dependencies` can stay hidden until they hold (`field_config.cta_unmet_display: "hidden"`) instead of showing inactive. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A button drawn inactive can draw its label and icon in their own colour (`field_config.cta_disabled_text_color`), e.g. grey on a grey disabled fill. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A `social_login` provider takes `show_icon`: `true` draws an envelope on the email button, `false` hides a provider's glyph. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- An `orbiting_icons` loader can hold still (`field_config.orbit_duration_ms: 0`) and draw a thin progress line above the orbit (`show_progress_line`). See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A text input or location input can centre or right-align its placeholder and text (`field_config.input_text_align`). A location input now takes its `field_style.font_size` and `placeholder_color`. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A stacked select can draw its unselected radios as filled discs (`field_config.radio_unselected_fill_color`). See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A `segmented_toggle` plans section takes `segmented_width`: `hug` sizes the control (native or coloured) to its plan
  names and centres it; `fill`, the default, spans the row as before.
- A `button` can carry an icon from an icon library (`field_config.button_icon`, before or after the label with `button_icon_position`). See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
- A chunky "3D" bottom edge under a button and under stacked select option cards (`border_bottom_width`, `border_bottom_color`, `selected_border_bottom_color`).
- A speech bubble's tail can sit on its leading side (`bubble_tail: "leading"`), with a border (`bubble_border_width`, `bubble_border_color`), text size and weight (`bubble_font_size`, `bubble_font_weight`), and `[word](color:HEX)` colour runs.
- An image can reach both side edges of the screen (`field_config.bleed_sides`).
- A stacked select option can show its image flush on the trailing edge (`option_image_position: "trailing_flush"`) and a trailing chevron (`option_accessory: "chevron"`).
- `settings.sign_in_test_mode` on an onboarding flow: a sign-in press moves on without signing anyone in, only with the
  sandbox environment and an `adn_test_` key. Off by default; ignored anywhere else.
- With no onboarding delegate, a step webhook may still answer the Social Login element's email provider (`email_login`): it carries no credential and only opens your app's own form. Every other sign-in or account action still needs `onBeforeStepAdvance`.
- Sign-in inside onboarding: `onBeforeStepAdvance` can answer `.complete` or `.completeWithDeepLink(url:)`. The flow ends
  and the link (or the pressed button's "After sign-in, open") opens. "Forgot password?" can open its own step. On a step
  with a sign-in action, email and phone are removed from responses, events and the step webhook, as passwords already were.
- Keep RevenueCat or Adapty for purchases and let AppDNA run the paywall: `AppDNA.billing.setPurchaseController(_:)`
  takes an `AppDNAPurchaseController` (a few lines that call your provider). Under `.revenueCat` / `.adapty`, a paywall
  plan tap and the restore button call it, and the paywall routes, dismisses and emits `purchase_*` events as with
  AppDNA's own billing. The SDK never finishes the transaction on this path. Without a controller nothing changes.
- `sdk_initialized` and `session_start` carry `billing_provider` and `purchase_controller`, so the console can check the
  app against Monetization → Setup → Purchases handled by.
- A paywall whose body is longer than the screen draws a scroll cue just above the pinned group (the CTA and anything
  pinned with it): a short fade in the page colour with a small down chevron. It shows only while more than 8 pt of the
  body remain below the visible area and goes away at the end; a paywall that fits shows none. No configuration. The
  fade used to be drawn whether or not anything was below.

### Fixed
- **A flow step that opens a paywall is reported as viewed once, not again when the paywall closes.** Closing a
  full-screen paywall over a step re-ran the step's appear work, so `onboarding_step_viewed`, `onOnboardingStepChanged`
  and `onBeforeStepRender` fired a second time for a step the user never left. Android already reported one view.
- A server-driven screen's CTA footer (`cta_footer` / `sticky_footer`) authored in the console drew no button: the
  console wrote `text` and colours at the top of the section and the SDK read only `primary_button`. A top-level
  `text` now draws as a `next` button, and the main button's `bg_color` / `text_color` / `corner_radius` are drawn.
- A deep link that arrives before your deep-link delegate is set (a push that cold-launched the app, routed right after
  `configure`) is held and delivered once when you set the delegate; a link an AppDNA surface routed falls back to the
  system after about 2 seconds with no delegate. It used to be lost, and `deep_link_handled` was recorded anyway.
- An onboarding, in-app message or paywall link to a screen in your app (`exampleapp://…`) crashed the app: it was handed
  to `SFSafariViewController`, which accepts only web pages. It now goes to your deep-link delegate (or the system), and
  `mailto:` / `tel:` / `sms:` open their apps.
- A keychain that refuses a read or write (for example a build without the Keychain entitlement) no longer drops the
  user's identity. The anonymous id and the identified user id were silently not stored, so each launch made a new
  anonymous id, forgot the user, and a returning user could change experiment arm on every launch. Both ids are now
  also kept in the SDK's own UserDefaults suite, read when the keychain fails, and the failure is logged once.
- An onboarding text area (`input_textarea`, and a form step's textarea field) draws its authored `field_style.background_color`, and its dark value, instead of the system white or black.
- A paywall section's container background, border and shadow cover its whole box, and a plan-bound features list the selected plan leaves empty takes no space.
- A paywall `timeline` (default vertical markers) draws each step at its own height; a step with a subtitle used to overflow its fixed row and the last one drew over the next section.
- `AppDNA.shutdown()` releases the session's remote config: a survey-update callback held the survey manager, which held the remote config, so the ended session's config stayed alive (and could be served until a new configure's bootstrap answered).
- `AppDNA.shutdown()` also releases the session's experiment manager: the event pipeline's experiment-exposure callback held it, and it held the pipeline and the remote config, so both outlived the session.
- A paywall Restore line above or below the CTA with no size authored draws at 12, as the console does (it was 15). An authored `restore_font_size` wins; the top corner and the footer row are unchanged.
- A `row`'s `element_height` is a minimum: a row whose content is taller grows instead of clipping it. A generated
  summary row authored at 72 with 16 padding showed only its first line (G11 run 4, the plan screen).
- A percentage child of a horizontal `row` is a fraction of the row on a real onboarding step. The row measured its own
  width through a preference that, inside the step, arrived once as 0, so the percentage fell back to a fraction of
  the whole column. A summary row of a 48px icon and an 80% text made the step about 27 points wider than the phone,
  and its heading started off the side inset (G11 run 4, the plan screen).
- one press leaves an onboarding step at most once. Tapping a `social_login` block's email provider calls the host twice (`email_login` and the older `social_login`), and nothing made sure that only one of the two answers could move the flow. Both calls are still made and the `social_login` answer decides, so a host that handles only `social_login` works as before and no host has to handle `email_login`; the `email_login` answer is used only when the `social_login` one does not move the flow on (a block, a stay, an unhandled reply). An answer for a step already left, or a flow already completed or dismissed, is ignored, and an identical tap still being answered is not sent again.
- A paywall text element's `text_decoration` (`underline`, `line-through`) draws on iOS 16 and later, as in the console; iOS 15 draws the text plain, as before. A paywall's Restore link keeps its `restore_text` style when `restore_text_color` is set.
- A paywall features item that has both an `icon` and an `image_url` draws the image, as in the console and on Android.
- A plan card's subtitle takes the plans section's `description` element style (the plan's own size and colour win), and `carousel_cards` with `name_row` spaces its pages by `card_gap`. Unset is unchanged.
- A paywall `features` section's rows take `item_font_size` and `item_font_weight` in every layout, as in the console. Unset is unchanged.
- A published onboarding block or message block whose `block_style` mixes negative and positive margins carries each negative side under `signed_margin_*` (with `0` under `margin_*` for older SDKs); the signed value is drawn where present.
- A paywall `header` section's image takes alt text (`alt`, the Console's **Alt Text** under **Header Image**), read by the same rule as an image section's: VoiceOver reads it as the image's description, and a blank or absent value makes the header image decorative and skipped. A header image used to have no description at all, so words drawn in it (a tier wordmark) were lost to screen readers. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- New: a paywall header's `text_wrap: "balance"` wraps its title and subtitle balanced (no orphan word).
- The `text_link` dismiss ("No thanks") is inked for what it is drawn on: an authored `pinned_panel_color` panel (it was
  read off the page, so a dark page drew it white on a white panel), or the dismiss `color` when set.
- A vertical `wheel_picker` that authors `highlight_color` draws its selection band in that colour (at 10%, as the date wheel does) with the SDK's own column; the system wheel drew its grey band whatever was authored. Unauthored wheels are unchanged.
- **An icon + label row no longer splits into equal halves.** A `row` with `row_child_fill` unset whose children are
  only a small mark (an `icon`, or an `image` / `lottie` at most 64 pt) and text drew the icon centred in the left half
  and its label in the right half, ~140 pt apart. It is now content-sized, as if `row_child_fill: false`; an authored
  `true` / `false` or `column_ratios` keeps its meaning.
- A sign-in or account press no longer advances when the onboarding delegate does not implement `onBeforeStepAdvance`.
  The step stays and shows "Sign-in isn't available right now. Please try again later." Other steps advance as before.
- `tap_anywhere_advances` and `auto_advance_seconds` no longer move the flow past a step with a sign-in action.
- A survey's response is sent and `survey_completed` is tracked at Submit, while the thank-you is on screen, once.
  `onSurveyCompleted` is called once the survey has left the screen, so a screen you present from it stays up. With a
  thank-you animation the released SDKs sent the response 2.5 s later, and leaving in between
  could lose the response when the app was killed. Closing the thank-you early is never reported as a dismissal. A review
  prompt or a feedback form waits until the thank-you has closed, and so do in-app message triggers.
- A subscription bought before your app had the AppDNA SDK could be reported as a NEW purchase (`purchase_completed`
  with its price, `subscription_started`, `onPurchaseCompleted`) when it renewed while the app was open. It no longer is.
  Released versions do this once per subscriber; purchases reported earlier are not corrected by the update.
- An Ask to Buy or interrupted purchase that is approved while the SDK is starting is now reported
  (`purchase_completed`, `onPurchaseCompleted`): the SDK listens to StoreKit from the start instead of after its first
  subscription check. A transaction StoreKit cannot verify is still skipped, and now logs a warning.
- A survey swiped away before Submit is reported (`survey_dismissed`, `onSurveyDismissed`) and no longer stops every
  later survey from showing until the app is relaunched.
- A paywall's `carousel_cards` plans page from a horizontal drag across a card. The pager was a `TabView`, which on a
  device did not page from a drag inside the paywall's scroll body, so only the first plan could be reached. It now opens
  on the selected plan, as on Android, and its dots are an adjustable page control for VoiceOver.
- An unstyled `testimonial` card on a dark paywall is a faint white tint instead of a near-white card, so its quote and
  attribution (drawn in the page's light text colour) are readable. A light page keeps the light grey card.
- **The time wheel's hour and minute columns loop.** A `date_wheel_picker` in `time` mode drew them as lists that
  started at 12 (or 00) and 00, so a wheel opening at 12:00 had nothing above the band and could not be scrolled from 12
  to 11 or from 00 to 59. They now wheel round as the system time picker's do, in 12- and 24-hour wheels; VoiceOver's
  adjust wraps with them. The AM/PM, year, month and day columns stay finite, and the stored answer is unchanged.
- On iOS 17 and later, a ruler measurement picker opens centred on its default value. It could open with the needle on the first tick, every tick to its right.
- A button with `element_width: "auto"` pads its label 20pt on each side, so its rounded corners no longer clip the first and last letters.
- A button's `style.font_size` / `font_weight` / `font_family` (and its own `font_size`) set its label; they were drawn as the default semibold body.
- In a `row`, a child with `element_width: "auto"` or a fixed width keeps its own width under `row_child_fill`, so the text beside a small icon gets the rest of the row.
- A linear loader with `show_percentage` no longer draws its small percentage when `loading_order` already draws the percentage headline.
- An inactive button with a chunky bottom edge draws the edge flat, in its own fill colour.
- A `speech_bubble` with `element_width: "auto"` hugs its text instead of spanning the width.
- The paywall close button no longer covers the first section when that section is not a header or a hero image
  (for example the plans first, on a sheet): the content starts below it.
  See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#the-close-button-never-covers-the-first-section).
- A **modal or fullscreen in-app message taller than the screen** (or than its bottom sheet or card) scrolls its
  hero, title, body and content blocks, and keeps its buttons pinned and tappable at the foot. It used to grow past
  the edge and push the CTA off screen with nothing to scroll. A message that fits is laid out as before. See
  [In-app messages](https://docs.appdna.ai/sdks/ios/in-app-messages#long-content).
- A button gated on an Agreement that holds several consents (`cta_dependencies` with `all_selected`, `answered` or
  `min_selected`) now turns active as its consents are ticked. Each consent is stored under `<field_id>.<consent_id>`, and
  the gate read `field_id` alone, so the button stayed inactive with every box ticked and the step could not be passed.
- A paywall header below another section (a hero image, a chart) keeps the full width: the close control's footprint
  is reserved only when the header is the first section, because below that the close floats over the section above.
  The header also no longer adds a 16pt margin on each side, so a large title wraps where it does on Android.
- A paywall's `carousel_cards` plans page from a horizontal drag across a card. The pager was a `TabView`, which on a
  device did not page from a drag inside the paywall's scroll body, so only the first plan could be reached. It now opens
  on the selected plan, as on Android, and its dots are an adjustable page control for VoiceOver.
- A numbered list draws its numbers at full strength in the item text colour; they were drawn at 60%, which put even
  a near-black brand colour below WCAG AA contrast on a light card.
- The `radio_list` plan style draws each plan as a rounded row: the selected row on `selected_bg_color` with a 2pt
  `selected_border_color` border, the plan name and badge, the trial line, the price large and bold (a second price
  after ` · ` in `price_display` goes on its own smaller line), and the savings line. It drew no trial line and no
  savings line on this style.
- New `trial_text_color` and `savings_text_color` on the plans section colour the trial line and the savings line on
  every plan style. Unset, they keep the paywall accent and green.
- The paywall scroll cue's chevron is drawn on a strip of solid page colour below its fade, so it no longer sits on
  top of the text of a body line the pinned group cuts.
- Unstyled secondary text on onboarding steps now meets a 4.5:1 contrast: an input's placeholder is #636874 on a light
  step (it was the system placeholder grey, about 1.7:1 on white) and white at 60% on a dark one (was 50%), and a
  loading checklist's unstyled pending rows use the same colour.
- A survey's or message's quieter text (scale end labels, captions, "Not now") steps closer to the text colour when
  its usual 40% blend toward the background would fall below 4.5:1; a near-black brand text colour measured 4.39:1.
- A paywall `icon_grid` item whose `icon` is a picker name (`zap`, `check`, `dollar-sign`) draws that icon, as the
  features list does; the grid tried every name as an SF Symbol, so names that are not one drew nothing. SF Symbol
  names keep drawing.
- An unstyled `testimonial` card on a dark paywall is a faint white tint instead of a near-white card, so its quote and
  attribution (drawn in the page's light text colour) are readable. A light page keeps the light grey card.
- A bottom-sheet survey no longer freezes the app on "Next": the sheet re-fits to the question after its height reports
  settle, outside the sheet's own layout pass, so a height that alternated with each re-fit can no longer loop.
- A bottom sheet (a message or a paywall presented as a sheet) whose drag the system cancels springs back into place;
  it stayed where the finger had dragged it, half off the screen, neither closed nor open. A swipe down that ends
  normally still closes it.
- A named icon (a feature row's `icon: "sparkles"`, any `IconView` without a colour of its own) takes the colour its
  container sets, as on Android. It drew in the system's default ink, so a paywall's feature icons came out black on a
  dark page instead of in `icon_color` (else the brand accent).
- A paywall whose plans are pinned to the bottom zone (`zone: "bottom"`) no longer hides the body behind them. The
  pinned group's height was measured ~60 pt short on a phone with a status bar, so it stayed pinned past the cap and
  the feature rows above it sat under the plan cards. It is now measured as Android measures it. When the group is too
  tall, the plans go back into the body first while a line authored after the CTA (a "Cancel anytime" guarantee) stays
  pinned with it, and a short fade above the pinned group shows the body continues.
- A bottom-sheet survey opens at the height the question on screen needs (up to the sheet's maximum) and re-fits as
  the respondent moves between questions; it opened at half the screen, cutting a four-option question to 2½ options
  until the sheet was dragged up.
- Every survey Submit shows a thank-you screen before the survey closes, with the respondent's `show_message`
  follow-up text when authored, else `thank_you_text`, else "Thank you!". Without a thank-you animation the survey
  closed with no acknowledgement.
- A medium / large sheet whose content is shorter than the sheet keeps its grab handle and content at the top edge; they were centred halfway down the sheet.
- Survey rating and CSAT stars read "Rating 4 of 5" to VoiceOver (they read "Favourite" five times), as on Android.
- An onboarding input whose `field_style` carries a key of the wrong type (for example `font_weight: 600`, a number
  where the key takes a word) now drops only that key, as on Android. Before, the whole input was dropped and a question
  showed no options. A numeric `font_weight` is read as its weight.
- A full-screen survey's strip under the status bar takes the survey's background colour (a gradient's first colour);
  it was black.
- A paywall plan whose product is not in the App Store says "This plan isn't available right now." with no retry
  button, instead of "Payment failed. Please try again.".
- A purchase made from a paywall sends that paywall's id, and the experiment the paywall was shown in (either bucket),
  with its server verification, so the subscription is attributed to the paywall and the experiment.

### Added
- **Survey question placement**: a question that fits starts at the top under a header bar or the progress bar (it is still centred when neither is drawn), and `image_position: "trailing"` draws a question's image as a 56pt rounded thumbnail beside its title instead of above it. See [Surveys](https://docs.appdna.ai/sdks/ios/surveys#rich-media).
- An in-app message's close control can sit top-left (`content.close_button_position: leading`). See [In-app messages](https://docs.appdna.ai/sdks/ios/in-app-messages#close-button-corner).
- **Survey info text, selection limits and a header bar**. A question of `type: "info"` draws static content (heading, paragraph, optional icon or image) that takes no answer and can share a screen with questions; `choice_config.max_selections` caps a `multi_choice` and draws an `n/max` counter (with an optional `selection_caption`) beside the CTA; `appearance.header_title` / `header_back` draw a header bar (Back, title, ✕). See [Surveys](https://docs.appdna.ai/sdks/ios/surveys#info-text-selection-limits-and-a-header-bar).
- **Paywall looks**: a plan badge as a full-width strip across the top of its card (`badge_position: top-banner`), a
  `grouped_list` plan layout (every plan a row in one card, hairline dividers, a check on the selected row), and an
  image section that runs edge to edge (`bleed`) and can fade into the page (`fade_bottom`).
  See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#full-width-plan-badge-grouped-plan-list-and-edge-to-edge-image).
- **A comparison table content block** (`comparison_table`) for onboarding steps and in-app messages, drawn by the
  paywall's comparison table from the same keys. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding#comparison-table-block).
- **A paywall FAQ section** (`faq`): questions that expand to their answers on a tap, the first optionally open,
  in the page's ink or authored colours. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#faq-section).
- **A ruler-style slider** (`input_slider` with `field_config.slider_style: "ruler"`): the value drawn large with its
  unit over a tick ruler that slides under a fixed marker; drag it, or adjust it with VoiceOver / TalkBack. The answer
  is stored exactly as the track slider's. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding#ruler-style-slider).
- **Survey options as chips or a grid** (`choice_config.display_style`): a `single_choice` / `multi_choice` question
  can draw its options as wrapping pills (`chips`) or a two-column grid of cards with the icon above the label
  (`grid`). Selection, `required` and `show_if` are unchanged; absent or any other value draws the rows it always did.
  See [Surveys](https://docs.appdna.ai/sdks/ios/surveys#option-layout-rows-chips-or-grid).
- **Social proof: award laurels, big-number stats, press logos**. A `social_proof` content block (onboarding steps and in-app message `content_blocks`) and the paywall `social_proof` section's new `award` / `stats` / `logos` sub-types draw an award between two laurel branches, two or three big figures over their labels, or a row of monochrome logos (or wordmarks), from `proof_items: [{ title, subtitle, image_url }]`, with `accent_color` / `text_color` and a caption. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding#social-proof-awards-stats-logos).
- A **`chart` block and paywall section**: a line or bar graph of 2–12 labelled points, with an optional highlighted
  point and bubble label ("Goal"), a gradient fill, point labels and a draw-in animation (off under reduced motion).
  It works on onboarding steps, in in-app message content blocks and as a paywall section. See
  [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding#chart).
- **Paywall packs** (consumables and add-ons): a plan with `quantity` draws its count large over `unit_label`, with no
  radio circle, and a per-unit line worked out from the price it draws, in that price's own currency ("4,49 €" for 3
  shows "1,50 € each"; `per_unit_format`, `per_unit_price_display` only for an authored price). A CTA text may carry
  `{price}` for the selected plan's price. Plans without `quantity` draw as before.
  See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall#packs-consumables-and-add-ons).
- **Several survey questions on one screen**: consecutive questions with the same `page` number share a screen,
  scroll together and are answered with one Next / Submit that waits for every required answer on it (a rating,
  follow-up chips and a comment, for example). A question with no `page` keeps a screen of its own. See
  [Surveys](https://docs.appdna.ai/sdks/ios/surveys#several-questions-on-one-screen).
- **Inline rich text** in a paywall's header title / subtitle and feature rows, an in-app message's title and body
  (every message type), and a survey question and its subtitle: `**bold**`, `*italic*`, `++underline++`,
  `~~strikethrough~~`, `[a phrase](color:FF7A00)` for a coloured run and `[a label](https://…)` for a tappable link.
  A string with no markup draws exactly as before. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall),
  [In-app messages](https://docs.appdna.ai/sdks/ios/in-app-messages) and [Surveys](https://docs.appdna.ai/sdks/ios/surveys).
- **A paywall or a modal message can be presented as a bottom sheet or a centred card** over the app
  (`layout.presentation` / `content.presentation`): height `fit` / `medium` / `large`, a dim or blurred backdrop in
  its own colour and opacity, a corner radius and a grab handle. A dismissible sheet closes on a swipe down or a tap
  on the backdrop; a non-dismissible one does neither. Unset, a paywall stays full screen and a modal stays the
  centred card it was.
- **Content blocks in an in-app message** (`content.content_blocks`, modal and fullscreen): the onboarding block
  vocabulary (heading, text, image, list with icons, badge, button, two buttons side by side, divider, spacer) drawn
  under the title and body. A block button's `next` / `continue` runs the message's CTA, `dismiss` / `skip` / `close`
  closes the message, and `link` opens its URL and keeps the message open. One malformed block is dropped on its own.
- **A survey question subtitle** (`subtitle`), a helper line under the question, styled survey-wide by
  `theme.subtitle_font_size` (default 15pt) and `theme.subtitle_color` (default the survey's secondary text colour).

### Changed
- VoiceOver can close a dismissible sheet from its backdrop ("Close") or with the escape gesture, and a sheet's last
  control sits above the home indicator.

## [1.0.94] — 2026-11-29

### Added
- An emoji-scale survey question can show captions under its first and last face: `emoji_config.low_label` and
  `high_label` (e.g. "Poorly" … "Great"), in the survey's quiet caption colour. Blank or unset draws no captions,
  as before. Set them in the console's survey editor.

### Changed
- **Surveys and in-app messages take their chrome from their own colours**. Option borders, the selected
  state, captions, the progress track and the close button are derived from the surface's background, text and accent
  colours, instead of fixed greys, near-white strokes or a red marker. Existing surveys and messages pick this up with
  no change to their configuration. See [Surveys](https://docs.appdna.ai/sdks/ios/surveys) and
  [In-app messages](https://docs.appdna.ai/sdks/ios/in-app-messages).
  - Surveys: choices, and NPS, likert and yes/no cells, are 56pt cards with a quiet stroke and a surface fill; the
    selected one has an accent stroke, a tinted fill and a check. The progress bar is 4pt. Questions default to 22pt
    semibold, left-aligned, when no size or weight is set. Next / Submit is 52pt tall, radius 14, and dims to 40% until
    a required question is answered. The free-text field is at least 120pt tall. Emoji faces have 56pt targets and the
    unchosen ones dim to 45%. "Not now" is a quiet link.
  - New survey theme keys: `option_stroke_color`, `option_stroke_width`, `option_selected_color`,
    `progress_track_color`, `progress_fill_color`, `required_marker` (`none`, `label`, `dot`) and `cta_height`.
  - In-app messages: the primary button is 52pt tall and honours `button_corner_radius` (default 14). The secondary
    and dismiss text are quiet links. The ✕ is a 44pt target on a small disc; on a modal it sits over the hero's top
    corner, so there is no empty band above the title. A modal is padded 24pt, its hero runs edge to edge, and its
    title and body default to 22 and 17pt. A fullscreen message keeps its button at the bottom of the screen.
  - New message content keys: `cta_height` and `close_button_style` (`disc`, `plain`).
- On a two-screen iPhone held half open (the book pose, iOS 27.1 or later), onboarding steps, paywalls, surveys,
  modal cards and full-screen messages keep their buttons off the fold. A one-column surface moves to the wider side
  of the crease, and a two-pane surface puts one pane on each side of it. Typed answers, the selected plan and the
  scroll position are kept. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).

### Fixed
- A plan card's price no longer breaks inside the number. When the store's price is longer than the
  authored one in a narrow side-by-side card, the card used to draw "$14.9 /month" with the last digit on
  the next line. The price now stays on one line, and the period moves below it as a unit when the two
  do not fit side by side. Prices that already fitted are drawn exactly as before.
- A full-screen survey's background now fills the side safe areas. On a two-screen iPhone, whose status bar sits on
  the trailing edge, and beside a landscape phone's notch, that edge used to show a black band. See
  [Surveys](https://docs.appdna.ai/sdks/ios/surveys).
- On iOS 27, a markdown link whose host mixes international letters with a percent escape
  (`[a](https://ä%41.com/x)`) is a link again, with the same ASCII host Android and iOS 26 give it
  (`xn--%41-pla.com`). iOS 27's markdown parser dropped the link and drew only its label.

## [1.0.93] — 2026-11-27

### Fixed
- A Lottie block saved before its playback rate moved to `lottie_speed` plays at the rate it carries as a number
  under `speed`. It used to play at 1×. An explicit `lottie_speed` still wins. See
  [Rich media](https://docs.appdna.ai/sdks/ios/rich-media).
- A social-proof paywall section whose `review_count` is not a number (display text such as `"12,400+"`) now loses
  only that count. The whole section used to be dropped. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- A paywall page gradient (`layout.background` of type `gradient`) now follows CSS angles, as the Console
  preview draws it: `180` (the default) runs from top to bottom and `90` from left to right. It used to be turned
  90°, so a top-to-bottom gradient ran from right to left. See [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).
- After a purchase, the paywall's own close closes only the paywall. This covers any `post_purchase.on_success`
  action, a restore, and the failure action `dismiss`. If your app had already closed the paywall from
  `onPaywallPurchaseCompleted` and had presented it from a screen that is itself presented modally, the SDK's close used
  to close that screen as well. `onPaywallDismissed` still fires once.

### Changed
- A paywall with no `post_purchase.on_success` now closes itself 2 s after a successful purchase. Before, it stayed
  open until your app closed it. The SDK closes it only while it is still showing, and only the paywall. If your app
  already closed it in `onPaywallPurchaseCompleted`, nothing more happens. `onPaywallDismissed` fires when the SDK
  closes it, so an onboarding flow that presented the paywall moves on to its `on_success_target`. See
  [Paywalls](https://docs.appdna.ai/sdks/ios/paywall).

## [1.0.92] — 2026-11-26

### Fixed
- `onEntitlementsChanged` (the delegate and the closure) no longer reports a subscription the store still holds as
  inactive when its expiry falls between the entitlement refresh and the delivery of the change. The report now uses
  the same clock the refresh decided with, so it matches what the SDK committed. Before, the follow-up expiry check
  found nothing new and the host kept "inactive" until the next change.
- A next-step rule whose target is a step of the same flow now goes to that step when the step's id begins with
  `screen_`, which is how the Console names the steps it creates. Such a rule used to be read as a Screens target,
  so the flow ended instead of moving on and the button looked as if it did nothing. A target that names no step of
  the flow still routes to its flow-graph node. See [Onboarding](https://docs.appdna.ai/sdks/ios/onboarding).
  Affected: 1.0.70 to 1.0.91. Flows published from the Console after its matching update also route correctly on
  those versions (the Console reshapes such rules in the copy it sends to devices; one `onboarding_rule_route`
  event marks each move it reshaped). Shared fixtures `step_advance/rule_target_step_id_with_screen_prefix`,
  `…_object_condition`, `rule_target_screen_step_via_route_alias` and `rule_target_screen_step_next_rule_dropped`.

## [1.0.91] — 2026-11-25

### Fixed
- A plan's `{{savings_percent}}` no longer overstates the saving when an authored price writes its currency in letters
  between the amount and its unit (`"25,00 zł per month"` on an annual plan against `"29,99 zł per month"` now reads 16%,
  not 93%). The unit after the amount skips a 1–3 letter currency the way it already skipped a currency symbol. See
  [Paywalls](https://docs.appdna.ai/sdks/ios/paywall). Shared fixture `billing/plan_savings_percent`.

### Changed
- Distribution: Swift Package Manager only. Nothing is published to CocoaPods Trunk any more (it is read-only from
  2 December 2026; 1.0.89 is the last version there, and 1.0.90 was never uploaded). CocoaPods apps install the
  release from its git tag:
  `pod 'AppDNASDK', :git => 'https://github.com/appdna-ai-inc/appdna-sdk-ios.git', :tag => 'vX.Y.Z'`
  (and the same for `AppDNANotificationExtension`). See
  [Installation](https://docs.appdna.ai/sdks/ios/installation#cocoapods).

## [1.0.90] — 2026-11-23

### Fixed
- A plan's badge is drawn in the `pill_selector`, `segmented_toggle` and `product_as_cta` plan layouts, with the same
  badge styling as a plan card. `pill_selector` draws it inside the pill under the price. `segmented_toggle` draws it
  centred above its segment. `product_as_cta` draws it on the button's top edge at `badge_position` (`inline`: under the
  plan name). A blank badge draws nothing. Before this, iOS drew no badge in any of the three layouts. See
  [Paywalls](https://docs.appdna.ai/sdks/ios/paywall). Shared fixtures `dto_parsing/paywall_plan_badge_*`.

## [1.0.89] — 2026-11-22

### Added
- In-app messages honour segment targeting. A message's `audience` (`segments`: shown only to people in at least one;
  `exclude_segments`: never shown to people in any) is checked against the current user's membership, which the SDK asks
  AppDNA for (`POST /api/v1/sdk/segments`, only when a message uses segments) when the configuration loads, when
  `identify` changes the user and after `reset`. The answer is kept for that user only and stored for the next launch.
  Until it has arrived, a message with segments is not shown; a message with no segments is shown as before. See
  [In-app messages](https://docs.appdna.ai/sdks/ios/in-app-messages). Shared fixture
  `audience_eval/message_audience_segments`.

### Fixed
- A `{{savings_percent}}` badge on a plan whose authored price is a per-month figure (`"$5.00/mo, billed yearly"` on
  an annual plan) states the real saving. The amount is read over the unit written right after it (`/mo`, `a week`,
  `per year`) before the plan's other words, so a $5.00/mo annual plan against a $19.99/mo monthly one reads "save 74%",
  not "save 97%". Shared fixture `billing/plan_savings_percent`.

## [1.0.88] — 2026-11-21

### Added
- In-app messages and surveys honour audience rules. A message's or survey's `audience_rules` (the same shape as an
  onboarding flow's or a paywall's: user traits, and `attribution.<field>` / `attribution.param.<key>` keys over the
  stored install attribution) decide whether it triggers for this user; a message or survey with no rules is shown to
  everyone, as before. With no attribution stored, an attribution rule does not match (except `not_exists`).
  `surveys.present(placement:)` now orders the surveys on a name like onboarding flows (higher audience priority, then a
  targeted survey before a catch-all, then lowest id) and skips one whose rules do not match. See
  [Target content by acquisition source](https://docs.appdna.ai/sdks/ios/api-reference#target-content-by-acquisition-source).
  Shared fixtures `audience_eval/message_audience_attribution_network`, `audience_eval/survey_audience_attribution_param`,
  `audience_eval/content_audience_trait_or_attribution`.
- `AppDNA.setAttribution(_:)` and `AppDNA.waitForAttribution(timeoutMs:_:)`: hand AppDNA the attribution your MMP's
  on-device callback delivers, and audience rules on onboarding flows, paywalls and experiments can target any
  acquisition field (`attribution.<field>`, `attribution.param.<key>`, with `starts_with`) on the first launch. Stored on
  the device and sent as the `attribution_set` event. Onboarding selection now evaluates audience rules for a user with
  no traits when attribution is stored. See
  [Target content by acquisition source](https://docs.appdna.ai/sdks/ios/api-reference#target-content-by-acquisition-source).
- `AppDNA.anonymousId`: the anonymous ID AppDNA keys this install's events by. Pass it to your mobile measurement
  partner (AppsFlyer, Adjust, Singular) as its customer user ID before the MMP starts, so AppDNA can join each install
  and its campaign to the person. Stable for the life of the install (it survives restarts, `identify` and `reset()`)
  and readable before `configure` finishes. See
  [Mobile measurement partners](https://docs.appdna.ai/sdks/ios/api-reference#mobile-measurement-partners). Shared
  fixtures `identity/anonymous_id_*`.

### Fixed
- Audience rules: `gte` and `lte` no longer match a user who has no value for the trait, or a value that is not a number. A paywall or onboarding flow targeted at `seat_count gte 10` was shown to every user who never sent `seat_count`. `gt`, `gte`, `lt` and `lte` now match only when both the trait and the rule value are numbers (a numeric string such as `"10"` still counts). Shared fixtures `audience_eval/gte_fails_closed_for_absent_trait`, `lte_fails_closed_for_non_numeric_trait`, `gte_lte_match_at_the_boundary`.
- **Published screens and flows reach the device.** `showScreen`, `showFlow`, screen slots, navigation
  interceptions and screen triggers used to end in `screen_not_found` unless the host had called `previewScreen`
  first: the SDK read the screen index but never the screens in it. The config load now loads every screen and flow
  the index lists (including slot and interception screens), and a cache miss fetches that one screen, or the flow
  and its screens, before giving up. Shared fixture `dto_parsing/screen_served_document`.
- **Screen triggers run on both platforms, and their caps survive a restart.** No tracked event ever reached the
  screen triggers, so a screen authored with a trigger never presented itself. Every tracked event (yours and the
  SDK's own) now runs them after in-app messages and surveys, and a host screen appearing runs the `on_screen` ones.
  iOS now evaluates session count, days since install, on-screen and user-trait triggers as Android does. Max
  impressions and cooldowns are kept on the device. Shared fixtures
  `event_emission/sdk_events_reach_message_and_survey_triggers` and `trigger_hold_is_bounded`.
- **What a user enters on a screen reaches your app.** Values typed or picked in a screen's content blocks stayed in
  the view, so `onScreenDismissed` and `onFlowCompleted` got empty `responses`. They are now keyed by the block's
  field ID, and a flow's navigation rules can branch on them.
- **A long survey question scrolls inside a bottom sheet.** At the sheet's first (half) height, a choice question with
  five or more options had its text cut to one line and its progress bar pushed above the sheet, and nothing scrolled.
  The question now scrolls inside the survey; its text wraps in full, and the progress bar, Back, Next and "Not now"
  stay on screen. A short question stays centred.

### Fixed
- A date answer drawn through `{{responses.<step>.<field>}}` (a `date_wheel_picker` or `input_date` in `date` mode, or
  a form step's `date` field) now shows in the phone's locale, medium date style (`Mar 15, 1990`, `15.03.1990`), the
  same day in every time zone. It used to show as stored (`1990-03-15`). The stored value, and what reaches your app,
  hooks and webhooks, stays `yyyy-MM-dd`. Shared fixture `template_engine/date_answer_draws_in_device_locale`.

## [1.0.87] — 2026-11-19

### Added
- Every onboarding flow, paywall, in-app message and survey event now carries `content_version`, the version of the
  content on screen, and `content_source_id` while the item shows another item's content (Serve instead). Purchases
  started from a paywall carry the paywall's two properties. Both keys are reserved: values supplied through
  `PaywallContext.customData` or other app properties under either name are dropped. See
  [Content properties](https://docs.appdna.ai/api-reference/auto-tracked-events#content-properties-which-content-was-on-screen).

## [1.0.86] — 2026-11-17

### Added

- **A plan badge can be a gradient.** `badge_gradient` on the `plans` section (`{ type, angle, stops: [{ color,
  position }] }`, the `cta_gradient` shape) fills every plan badge with a linear gradient when it has two or more
  coloured stops; otherwise the badge keeps the solid `badge_bg_color`, then the brand accent. `angle` is CSS degrees
  (default 90, left to right). Shared fixture `dto_parsing/paywall_badge_fill`.

- **A text input can be checked by your app while the user types (`onValidateInput`).** Turn on "Check with your app"
  on a Text, Email, Phone, Number or URL input in the console, and the SDK calls
  `AppDNAOnboardingDelegate.onValidateInput(flowId:stepId:fieldId:value:) async -> InputValidationResult?` after the
  field's debounce (600 ms by default) or on return / leaving the field. Answer `.valid(message:)` or
  `.invalid(message:)`; the field draws a green or red border with the message. A newer value cancels the check in
  flight, a late reply is discarded, and no answer within the field's timeout (5 s by default) means "no answer". An
  invalid value blocks Continue; a tap while a check runs waits for the answer; with no answer the user continues
  unless the author chose "Block until it's checked". Offline, the field says so and checks again when the connection
  returns. An app that does not implement the hook gets a plain text input and one warning per field. Each check tracks
  `input_validation_result` (never the value). New `field_style` keys `valid_border_color`, `checking_border_color`,
  `valid_text_color`. For wrapper bridges, `InputValidationResult.decodeBridgeReply(_:)` and `bridgeTimeout`.

- **A Select or segmented question can start with an answer chosen by the author.** `field_config.default_value` on
  an `input_select` (single or multi, every display style) or an `input_segmented` names the option(s) drawn selected
  when the question shows. The default is written as the answer at that moment, as a tap writes it, so a required
  question with a default lets the user continue at once and a summary tile draws the option's label. A restored or
  host-set answer wins over it, a value that names no option is ignored, a number is read as its string, and a
  multi-select keeps the default's order and `max_selections`. Without a default nothing changes.

### Changed

- **A stack child's width is honoured.** A child of a `stack` with an `element_width` (a percentage of the stack, `px` or
  a bare number) is drawn at that width and placed by the stack's alignment, as the console preview draws it; it was drawn
  full width. Flows published with `settings.placement_rules: 2` only.

- **A block with no horizontal alignment that is narrower than its row is centred everywhere, and Android and the
  console preview now draw it where iOS does.** iOS already centred such a block in its column. Two iOS cases change:
  a top or centre zone whose blocks all hug their content sat at the leading edge and is now centred, and an unaligned
  `badge` is centred again (an earlier change on this unreleased version had moved it to the leading edge). The zone
  change applies only to flows the console has published with `settings.placement_rules: 2`; a flow published before
  keeps its placement until it is published again.

- **The first-launch deferred-link check no longer makes iOS ask "Allow Paste?" for text that is not a link.** It
  read the pasteboard on every first launch, so a user who had copied anything in another app saw a paste prompt, and
  the read blocked its thread until they answered. It now reads only when iOS reports, without asking, that the
  pasteboard holds a web link (`detectPatterns`, `.probableWebURL`), and it reads off the main thread. The visitor id is
  taken from a link carrying `appdna_visitor` (`https://yourapp.com/install?appdna_visitor=<id>`) and only that link is
  cleared. The older `appdna:visitor:<id>` text is not a web link to iOS, so iOS no longer reads it; a web page should
  copy the URL form.

- **Every date picker works in the app's time zone, a date-only one too.** A `date_wheel_picker` or `input_date` in
  `date` mode, its calendar, and a form step's `date` field number their days in the time zone set for the app in the
  console (UTC unless changed), as the time and date-and-time pickers already did. So the day a picker opens on,
  `today` and offsets such as `-18y` in `default_date_value` / `min_date` / `max_date`, and the "today" that
  `allow_past: false` / `allow_future: false` compare against are the app's, not the phone's; near midnight they named
  different days. A form step's `time` and `datetime` fields now store the shapes every other time answer stores, the
  wall time in the app's zone with its offset (`23:03:00+09:00`, `2026-11-15T23:03:00+09:00`); they stored `HH:mm` and
  `yyyy-MM-ddTHH:mm:00` with no zone. A time picker with nothing picked yet opens on the current time in the app's zone.

- **Buying a plan the user already owns completes the paywall, as on Android.** A re-buy of an owned subscription or
  non-consumable now calls `onPaywallPurchaseCompleted`, so a host that closes its paywall there closes it; before,
  the paywall stayed open and nothing happened. Revenue is unchanged: it still emits `purchase_restored` (reason
  `item_already_owned`), not `purchase_completed`, and the billing delegate's `onPurchaseCompleted` stays silent.

- **A date-and-time or time wheel with no default opens at 12:00 on both platforms.** With nothing saved and no
  `default_date_value`, the wheel opens on today at noon in the app's time zone. iOS meant noon but took it in the
  phone's zone and drew it in the app's, so it could open on another hour (20:00 for a phone in California with
  the default UTC app zone); Android opened at 00:00. Nothing is stored until the wheel is moved, as before.

- **An image with no description is decorative, and screen readers skip it.** An onboarding image block, a
  paywall image section or a screen image section whose Alt text is blank or unset is now hidden from VoiceOver
  (it was announced as "Image", or with no description); one with Alt text is read as that text, as an image. An
  in-app message's image and a survey question's image have no description field, so they are always skipped.

- **On a wide window, a surface is a centred column, and a landscape iPad splits it in two.** Onboarding steps,
  paywalls, full-screen messages and surveys lay out in a centred column at most 560 points wide, with the background
  still filling the window; a phone in portrait is unchanged. On a regular-width window that is wider than tall and at
  least 720 points wide, an onboarding step shows its visual beside the content and pinned button, a paywall shows its
  pitch beside its plans and pinned zone, and a full-screen message shows its hero beside its copy. Resizing the window
  (Split View, Stage Manager, rotation) keeps the step, the answers and the selected plan.

- **A required segmented question starts with nothing selected.** An `input_segmented` with `field_required: true`
  no longer preselects its first option, so Continue waits until the user picks one. An optional one still starts on
  its first option, and an author-set `default_value` is drawn selected either way.

### Fixed

- **A paywall comparison table draws the styling the console sets, and reads on a dark paywall.** The header row was a
  fixed `#F9FAFB` while its text followed the page, so on a dark paywall the column headers were white on near-white.
  The header row is now the page's text colour at 6% unless `header_bg_color` is set, and the section reads
  `header_text_color`, `header_font_size`, `header_font_weight`, `cell_text_color`, `cell_font_size`,
  `cell_font_weight`, `border_radius` (`corner_radius` wins), `row_alt_bg_color` (striped rows), `feature_header`
  (the top-left header, empty unless named) and a column's own `table_columns[].color` (its header and ticks). A row
  with fewer values than columns keeps its cells under their headers. Shared fixture
  `dto_parsing/paywall_comparison_table_style`.

- **A block with a percentage width is drawn when it is the only block in its zone.** A 60%-wide button alone in
  the pinned zone (or any block with an `element_width` under 100% with no full-width sibling) was a fraction of its
  own width rather than of the zone, so it shrank on each layout pass until it was not drawn at all. It is now that
  fraction of the zone, as on Android and in the console preview.

- **A surface no longer narrows itself as it opens on a wide window.** An onboarding step, a paywall, a survey or a
  full-screen message on a window wider than the 560-point column could open at the window's width and shrink to the
  column over about half a second, because the first measurement of the window landed in an animated transaction. The
  column is now applied without animation, so the first frame drawn is the final one. Phones in portrait are unaffected.

- **A link inside a step sheet opens in the in-app browser,** as a link on the step does; it opened Safari and left the app.

- **A consent ticks from its words, not only its box.** A tap anywhere on an Agreement consent's text ticks or unticks it,
  as the 22-point box does; a link inside the text still opens the link and does not tick. On a step and inside a step's
  sheet alike.

- **A long segmented answer wraps to two lines instead of being cut to one.** An `input_segmented` drew every label on
  one line, shrunk to 80% and then cut with an ellipsis, so on a phone the answers of a quiz could not be read. A label
  now wraps to at most two lines, centred, every segment is as tall as the tallest, and a label longer than two lines is
  cut there. The console warns when an answer will not fit in two lines.

- **A bare-number `element_width` / `element_height` is points, as the console preview draws it.** A width written
  without a unit as a JSON number (`120`) was dropped by the decoder, so the block filled its row; a string `"120"` was
  drawn, but its `horizontal_align` had no box to act in. Both forms are now 120 points, and an aligned block with a
  bare-number width is placed by its alignment, as one with `120px` is.

- **A rule on a later step that reads an earlier step's consent now matches.** A multi-consent Agreement answers each
  consent under `<field_id>.<consent_id>`, so a later step addresses it as `<step_id>.<field_id>.<consent_id>`. The
  key was split at its last dot, which named no step, so the rule never matched and the flow fell through to the next
  step in order. Every dot is now tried, last first; keys that matched before match the same way.

- **A text input draws its focused and error border colours.** A single-line text input (`input_text`, `input_email`,
  `input_phone`, `input_number`, `input_url`) stroked `field_style.border_color` in every state, so the console's
  Focused Border and Error Border colours did nothing. It now strokes `error_border_color` while the field is in error,
  else `focused_border_color` while it has the keyboard, else `border_color`, the same rule as Android. Nothing puts a
  text input in error yet; the error colour applies once a setting does.

- **A "link" button inside an option's bottom sheet opens its link.** It did nothing on iOS, while Android opened it.
  A `link` button in an option's `sheet_blocks` now opens its URL in the in-app browser and keeps the sheet open, as a
  `link` button on a step does. The URL is scheme-checked first. The "Add widget" how-to sheet still opens nothing.

- **"Maybe later" on a permission step no longer raises the OS permission prompt.** On a `permission` step that has a
  button with the `permission` action, a second button authored as `next` (a "Maybe later" or "Not now") ran the
  permission request too, so the user who declined saw the OS sheet anyway, and on iOS the app's one notification ask
  was spent on them. A `next` button now asks only when the step has no `permission` button, which is the case of a
  step whose one CTA was authored as `next`. When the step has a `permission` button, `next` advances without asking
  and records no `permission_<type>` outcome. A `permission` button inside a Multi-buttons, row or stack counts too.

- **A badge with no alignment sits at the leading edge, as on Android and in the console preview.** A top-level
  `badge` block with neither `horizontal_align` nor `vertical_align` was centred in the step's column, with or without
  an entrance animation, while Android and the console preview put it on the left. It now sits at the leading edge.
  A badge with an authored `horizontal_align` is placed as before.

- **Every icon the console offers draws.** Material `shopping_cart`, `account_circle` and `done` had no SF Symbol and drew a
  question mark. A Lucide component name (`CheckCircle`) is now read as `check-circle`, so a mapped icon saved in that
  form draws too.

- **Text inputs are named for VoiceOver and TalkBack.** A text, number, email, phone, URL, password, textarea or
  location input, as a content block or a form step's field, now carries its label (else its placeholder) as its
  accessibility name. The label was drawn as a separate text above the field, so a screen reader landed on an unnamed
  text field, and UI automation could not find the field by name.

- **A required field's asterisk trails its label when the label wraps.** The `*` was drawn beside the label, so a
  label on two lines left it at the edge of the row next to the first line. It is now part of the label's text, on
  content-block fields and on the legacy form step's fields, on both platforms.

- **The selected segment of `input_segmented` draws its authored colour.** iOS drew the system grey pill whatever
  was authored, because a segmented `Picker` ignores `.tint`. The control is now drawn by the SDK, as on Android:
  the selected segment takes `field_style.fill_color`, else `active_color`, else the brand accent, and its label
  contrasts with a light fill on both platforms.

- **A chip is as wide as its label, on one line.** `input_chips` laid its chips out on iOS in an adaptive grid where
  every chip got an equal cell, so a label longer than the cell wrapped inside its chip, sometimes mid-word. Chips now
  hug their labels and flow onto the next row, as on Android; a label wider than the whole row truncates on one line.

- **`survey_question_answered` is sent once per question, not once per keystroke.** A typed answer is sent when the user
  moves on with Next or Submit, with the full text (not if it is blank); a tap answer (NPS, choice, rating, …) is sent
  when it is picked, as before, and an answer the same as the one already sent is not sent again. A typed answer sent
  one event per character, so per-question analytics counted partial strings as answers.

- **A screen's or survey's unstyled text follows its own background, not the phone's appearance.** A screen with a
  white background drew its unstyled text (and a section's, on the section's own fill) in the phone's appearance, so
  in dark mode it was white on white; a white survey lost its question and its "Yes" label the same way. Default text
  and system controls now resolve against the authored background — dark ink on a light one, light ink on a dark,
  gradient or image one — and follow the phone only when no background is authored. Authored colours still win.

- **Server-driven screens draw their sections.** The section renderers were registered only in tests, so every
  screen, slot and preview drew its background and close button and nothing else. They are now registered the first
  time a screen renders.

- **The `animated_loading` spinner takes the block's colour.** The spinner of a checklist or circular loader was drawn
  in the system tint, so it could vanish on a light step in dark mode. It now uses `progress_color`, then
  `accent_color`, then the app's brand accent — the same colour Android uses.

- **A hand-off to your own billing provider shows no "Payment failed" banner.** Under a provider that owns purchases
  (Adapty, or RevenueCat when its SDK is not linked) a paywall tap reports `providerNotAvailable` so your app can buy
  with the provider. With no `post_purchase.on_failure` authored, the paywall now shows nothing for it, as for a
  cancel; an authored `on_failure` still runs. Every other failed purchase still shows the default banner. Shared
  fixtures `billing/paywall_failure_default_by_error_type` and `billing/paywall_failure_provider_handoff_is_silent`.

- **Every card plan layout shows which plan is selected with a circle.** `mini_cards`, `single_hero` and
  `carousel_cards` drew no selection circle; they now draw a filled check on the selected card and an empty ring on the
  others, at the card's top trailing corner, as `grid`, `horizontal_scroll` and the vertical stack already did, and as
  Android draws them.

- **The trial badge, a plan's trial line and its feature checks match the paywall's own colours.** With no colour
  of their own they were drawn in the brand accent, or indigo when none is set, whatever the paywall's theme. They now
  take the paywall's accent: the CTA's authored colour (`cta.style.bg_color`, then `cta.bg_color`), then the brand
  accent. The social-proof trial badge also honours its own `badge_color` (the console's "Badge Color"), which was
  ignored. Shared fixture `dto_parsing/paywall_trial_badge_color`.

- **A failed purchase always tells the user.** A paywall with no `post_purchase.on_failure` showed nothing when a
  purchase failed (a product the store does not have, a declined card, a store outage): the button simply became
  tappable again. It now shows the error banner, "Payment failed. Please try again.", as `show_error` does. A
  cancelled or pending purchase stays silent. An authored `on_failure` is unchanged.

- **A generated message's or paywall's animation and video play on both platforms.** An in-app modal draws a
  video hero (`video_url`), muted and looping with no controls, as the full-screen message and Android already did;
  before, it skipped to the image. A paywall `video` / `video_background` section honours `video_autoplay` and
  `video_loop` (it always waited for a tap) and shows no player controls when it autoplays. A blank `lottie_url`,
  `rive_url` or `video_url` on a message hero, or a blank URL on a paywall animation or video section, is no media:
  the next hero draws, or the section draws nothing. Shared fixtures `dto_parsing/message_hero_media` and
  `paywall_media_section_playback`.

- **When several served experiments name one paywall, flow, message or survey, the same one decides on every launch,
  and on both platforms.** The surface resolver walked the served experiments in dictionary order, which Swift
  randomises per process, so with a served config that had diverged from the rows (an experiment whose removal never
  landed, still listed as running) the arm a user saw could change between launches, and iOS and Android could draw
  different experiments. They are now tried most recently started first (`started_at_ms`), ties by experiment id; the
  first one the user is in decides. Shared fixtures `experiment_serving/several_experiments_on_one_entity_*`.

- **An onboarding step's options are reachable by UI tests and VoiceOver.** An invisible helper view behind every
  scrolling onboarding step was the size of the whole step, and the accessibility tree showed it as an empty element
  over the step's content. Touch was not affected, but XCUITest reported a list Select's options as not hittable,
  and a test or VoiceOver user exploring by touch could land on the empty element instead of an option. The helper
  is now a single point, hidden from accessibility.

- **A push image URL that answers an error no longer shows as a broken attachment.** The Notification Service
  Extension attached whatever body the image download returned, so an expired link's 403 page or a 404 was attached as
  the image. Only a successful response whose body is an image or video is attached now; otherwise the push shows as
  text, as on Android. Redirects are still followed.

- **A queued event batch is deleted only when the server refuses its content.** An event upload answered 401, 403,
  404 or with any other 4xx (except 408 and 429) used to delete its batch from memory and disk and count it as dropped,
  so an outage behind a tunnel or proxy that answered 401 lost every event queued during it. Now a batch is dropped,
  and counted, only on a 400, 413 or 422 that carries the AppDNA API's JSON error body. A 401 or 403 keeps the events
  and pauses uploads until the next foreground or `AppDNA.flush()`; a 404, 409, or an answer that is not the API's own
  (an HTML page from a tunnel, captive portal, proxy or load balancer, whatever its status) keeps them and retries. The consent signal follows the same rule: a 401 / 403 / 404 or a
  proxy's page is retried instead of dropping the signal until the next launch.

- **A paywall `text_style` that sets only some fields keeps the element's own typography.** A style that set only a
  colour (as the server's contrast pass writes) replaced the element's default font with the 16pt body font, so a
  header title drew at body size. A style now changes only the fields it sets, at every paywall text element, as on
  Android; a style without a colour keeps the element's default colour, and one without an alignment keeps its
  alignment.

- **An onboarding list's or a survey's colour-only text style keeps the default size.** A list `style` or a
  survey `question_text_style` that set only a colour redrew the list items, and a survey's answer options, at 16pt
  instead of the 17pt body size, and the survey theme's font and size were lost. A style now changes only the fields
  it sets there too.

- **An in-app message triggered while the app is in the background is shown when the user opens the app.** A background launch (a silent push, a background fetch) tracks events such as `session_start`, and a message triggered by one was drawn into the scene that launch connects in the background: it counted as shown, `in_app_message_shown` was tracked and a `once` message was used up, while nobody could see it. Only a scene in the foreground is drawn in now. A message triggered with none is held, not counted, and shown the next time the app becomes active, if it is still published, inside its dates and allowed by its frequency. It is shown once however often it triggered, and several held messages are shown one at a time in trigger order.

- **A journey's in-app message delivered during a background launch is shown when the user opens the app.** When the app was running in the background with no window (woken by a push or a background task), the SDK tried to show a message a journey sent for about 10 seconds, then stopped. The message stayed unshown until the app was next launched from cold. It is now shown the next time the app becomes active, unless it has expired, and it is still shown only once.

- **A journey's in-app message is no longer drawn while the app is in the background.** A background launch (a silent push, a background fetch) can connect a scene with a window while the app is not on screen. The SDK drew a waiting message there at once, marked it shown and counted `in_app_message_shown` while the user was not looking; if the system then ended the app before the user opened it, the message was never seen and not sent again. Only a scene in the foreground is used now. A message that arrives during a background launch is shown when the user opens the app, as on Android.

- **A journey's in-app messages reach users who have not signed in.** The SDK listened for messages a journey sends only after `identify`, so a journey's "Send in-app message" step to an anonymous user was counted as sent and never shown. The SDK now listens from `configure` on the device's anonymous ID; after `identify` on the anonymous ID and the user ID (a journey that started before sign-in keeps sending to the anonymous ID); after `reset()` on the anonymous ID again. A message that arrives while another is on screen is shown when that one closes, a message that cannot be drawn yet (no window at a cold launch) is retried, and a message is never shown twice.

- **`identify` and `reset` called right after `configure()` are applied.** `configure()` returns at once and builds the SDK in the background, and an `identify` (or `reset`) called before that build had run did nothing: no user id was stored, no `identify` event was sent, and nothing was logged, so restoring the signed-in user at launch ran the session as anonymous. Such calls are now held and applied, in the order they were made, as soon as the SDK has configured; an event tracked after the `identify` carries the user. The same holds for `setPushToken`, `setPushPermission`, `trackPushDelivered`, `trackPushTapped` and `reportPayingUser`. An `identify` made before `configure()` still does not store the user id (there is no identity yet, as on Android), and now logs a warning.

- **A day can be picked on the Calendar style inside an onboarding step.** A Date Picker in its Calendar style (`picker_variant: graphical`, the default for a date) and an inline Date or Date-and-time field with the Calendar variant drew the system calendar, whose day cells took no tap inside a step: only its month arrows and year header worked. The calendar is now drawn by the SDK — the same month grid the range calendar uses, with the month and year header opening a list of years — and a tapped day is stored (a date and time keeps its time of day, set from a time field under the grid). VoiceOver can pick a day too.

- **The Date Picker draws the style chosen in the console.** `field_config.picker_variant` (`graphical` · `wheel` · `compact`) decides what a `date_wheel_picker` draws; unset, a date is the calendar and a date-and-time or a year the wheel. A **Date** field (`input_date` / `input_datetime`) with `picker_presentation: inline` — the console's default — always drew the calendar, so its Picker Variant changed nothing: it now draws the variant chosen.

- **Every colour of a measurement wheel picker can be set.** The `wheel` and `dial` styles drew their band, the value on the band and the rows around it from the ruler's keys, and the unit label, the field label and both unit-toggle labels in colours no key reached. Each part now has its own `field_config` key: `band_color`, `band_text_color`, `row_text_color`, `unit_color`, `label_color`, `toggle_active_text_color` and `toggle_text_color`, beside the existing `needle_color`, `tick_color`, `track_color` and `toggle_active_color`. Unset keys draw what was drawn before.

- **In-app messages and surveys trigger on the SDK's own events.** A message or survey whose trigger is an event the SDK tracks itself (`app_open`, which is the console's default message trigger, `session_start`, `onboarding_flow_completed`, the purchase events, and the others on the auto-tracked events page) never appeared: only events passed to `track()` were checked against triggers. Every tracked event is now checked once, message first. Events tracked before the SDK has its config, such as `app_open` on a cold launch, are held (up to 32) and checked once the config is ready; a config cached from an earlier launch, or bundled in the app, is used at once. A message never triggers on the `in_app_message_*` events and a survey never triggers on the `survey_*` events, so showing one cannot show another of the same kind.

- **A paywall's pinned plans and button sit on the paywall's own colour.** The pinned zone at the bottom of a paywall
  had no background, so the scrolling body showed through it: feature rows could be seen between the plan tiles and
  inside an unselected one. The pinned zone now paints the page's colour, or a gradient's end stop; a paywall with an
  image or video background is unchanged. Android already laid the body out above the pinned zone.

- **A select answer drawn in text shows the option's label, not its stored value.** A `{{responses.…}}`,
  `{{onboarding.<step>.<field>}}`, step or input token that names a Select, Segmented or chips answer now draws the
  picked option's label (a multi-select: the picked labels, comma-joined), where it drew the option id or the
  token's fallback. This holds for an answer with no tap behind it (a resumed flow, a default, a host-set answer), on a
  later launch's paywall, message or screen, and when two steps share a field id (each answer draws its own step's
  option). A stored value, a URL and a hook's headers keep the option id.

- **A list on its own card draws the card across the row.** A `list` with an `element_width` and a `block_style` card
  hugged its longest row, so its card was narrower than the copy above it while the console preview drew it full width.
  A list with an authored width now fills that width before its card is drawn; an unsized list still hugs.

- **One tap on a button moves a tap-anywhere step once.** On a step with `tap_anywhere_advances: true`, a tap on a
  button ran the button's action and the tap-anywhere advance, so the user skipped the next step. A tap a control
  handles now acts only as that control, as on Android.

- **A date or time field is readable in any appearance.** The sheet a compact date or time field opens drew its wheel
  in Light while the sheet followed the phone, so in Dark the date being chosen was black on a dark sheet; the sheet,
  its wheel and its Done button now take one appearance (the authored `color_scheme`, or a light `text_color`, else the
  phone's). An unstyled date or time value on the step takes its ink from its own fill, else from what is behind it; it
  could be black on a dark step. An authored text colour still wins.

- **A summary tile keeps its words whole, and a row of tiles shares one height.** A word wider than its tile broke
  mid-word. A tile's value now shrinks until its longest word fits (down to half size) and wraps between words, and
  every tile in a row is as tall as the tallest.

- **A paywall with no background draws a readable header.** With no authored background the paywall is drawn on the
  system background, but its header text was judged against white, so it could be white on a light page. The header now
  reads the page the paywall really paints.

- **Unstyled controls follow the step's background, not the phone's appearance.** Option labels, segmented controls,
  chips and other unstyled parts of a step took the phone's appearance while the step's background was authored, so a
  light step on a phone in Dark drew white labels on white. Each block now takes its appearance from what is drawn
  behind it; an option or dropdown with its own fill is judged by that fill, a sheet keeps the phone's appearance, and
  authored colours still win. Steps built without content blocks (the older step types) follow the same rule.

- **The close control and Skip read on a light step in Dark.** An unstyled close (X) and Skip followed the phone's
  appearance and drew pale grey on a white step when the phone was in Dark. They now use a fixed colour for a light
  step; an authored `icon_color` still wins.

- **A rule on a number answer matches however the number was written.** A rating answer is stored as a number, a
  published rule value of `4` is read as a whole number, and the console can write `"4"`; they were compared by type, so
  a 4-star answer fell to the fallback rule. Next-step rules, block visibility, form dependencies, a survey's `show_if`
  and event conditions on surveys and messages now compare numbers by value. Two pieces of text still compare exactly.

- **An in-app message draws its authored font and sizes.** `font_family`, `title_font_size` and `body_font_size` were
  dropped before the message was drawn, so every message used the default type. They are now applied, as on Android.

- **A step the user has scrolled stays where they put it.** On a step that scrolls to keep a location field's provider
  logo in view, a scroll the SDK asked for just before the user's drag could land after it on a slow device and take
  the step back. A move that lands within a second of the user's drag, away from where they left the step, is undone.

### Added

- **Sheets inside a step.** A step's `sheets` slide up over it, opened by an `open_sheet` button or by Continue when
  a required answer it is missing is in a sheet (then no "Please fill in" message; the sheet's `next` re-runs Continue).
  A sheet's inputs are the step's answers, live, and the step's gate counts them; a swipe or a scrim tap closes it
  without declining anything. Drawn in the step's own hierarchy, not `.sheet`. Events `onboarding_sheet_opened` and
  `onboarding_sheet_closed`. `close_sheet` closes it from inside.

- **Social Login draws Meta's official Facebook mark.** The `facebook` provider drew a bold letter "f". It now draws the
  Facebook logo from Meta's brand asset pack, unmodified: the blue mark on a light, outlined or minimal button, and the
  white mark on a dark fill (the default Facebook fill is dark). `icon_style: monochrome_light` gives the white mark and
  `monochrome_dark` the blue one, because Meta allows the logo only in Facebook Blue or white. It is drawn at 20 points
  with half a logo's width of clear space to the label. Provenance is in NOTICE.md.

- **Part of a heading in its own colour, and Justify for headings and rich text.** A `heading` whose text carries a
  `[word](color:EE6885)` run draws that word in that colour, as `rich_text` already did; a heading with no such run
  draws exactly as before. `style.alignment` (heading) and `base_style.alignment` (rich text) accept `justify`, which
  fills every line but the last edge to edge. On iOS a justified block is drawn through UIKit, keeping its bold,
  italic, colour runs and links (which still open in the in-app browser).

- **One Agreement element can hold up to five consents.** With `field_config.consents`, each consent has its own
  text, colours and `required`, drawn one under another. Each answer is stored as its own boolean under
  `<field_id>.<consent_id>`, so rules and `{{responses.*}}` read a consent like any other answer, and each required
  consent gates the CTA until it is checked. An Agreement without `consents` is unchanged.

- **A Share button action.** A button can now open the phone's share sheet (iOS `UIActivityViewController`, Android an
  `ACTION_SEND` chooser) with text and an optional link set in the console: on an onboarding button or a
  Multi-buttons child (`action: "share"`, `share_text`, `share_url`; the step stays), on an in-app message CTA
  (`cta_action: { type: "share", text, url }`; the message closes, then the sheet opens) and on a paywall extra
  button (`action: "share"`, `share_text`, `url`; the paywall stays). Text and link are trimmed; with neither,
  nothing opens. No event is tracked, because Android cannot report whether a share was completed.
- **Push deliveries are confirmed by the device, also while the app is closed.** The Notification Service
  Extension (`AppDNANotificationExtension.NotificationService`) now confirms every AppDNA push to AppDNA: the push
  carries a signed receipt (`receipt_url`, `receipt_sig`), which the extension posts over HTTPS before it hands the
  notification back (at most 8 s). The server sends every push `mutable-content: 1`, so the extension runs for a plain
  push too. With an App Group named under `AppDNAAppGroup` in the Info.plist of the app and the extension, the
  extension also hands each delivery to the app, which tracks `push_delivered` for it once when it next runs.
  `reportsDelivery` (override to `false`) opts out. Without the extension, a push that arrives while the app is closed
  is counted as sent, not delivered.


- **A step that advances by itself can show a countdown.** `auto_advance_indicator` on the step (beside `auto_advance_seconds`): `show` (default false), `style` (`text`, `bar`, `both`), `text` (`{seconds}` = whole seconds left), `text_color`, `font_size`, `bar_color`, `track_color`, `bar_height`, `position` (`top`, `bottom`). The countdown takes its own space above or below the step, so it never covers the heading or a pinned button. Off by default, so published flows are unchanged.

- **An "Add widget" button action.** An onboarding button (top level, or a Multi-buttons or Row child) with `action: "add_widget"` helps the user put the app's own widget on the Home Screen. iOS lets no app add a widget, so the button opens the how-to the author wrote (`howto_blocks_ios`, ordinary content blocks) in a bottom sheet over the step. The step advances when the how-to's Done button is tapped, or by itself when the user comes back from the Home Screen with a new widget placed; closing the sheet any other way returns to the step. The outcome is written into the step's answers as `widget_status`, so `next_step_rules` can branch on it: `added` when a widget of a new kind and size appeared; `not_added` when the user had none of the app's widgets before and none appeared; `unknown` when they already had one and nothing new appeared (WidgetKit reports one entry per widget kind and size, so a second widget of a size already placed cannot be seen), or when the widgets could not be read; `unavailable` when the app ships no WidgetKit extension. New events: `widget_add_tapped`, `widget_howto_shown`, `widget_howto_dismissed`, `widget_added`, `widget_not_added`, `widget_add_unknown`, `widget_add_unavailable`. The SDK now links WidgetKit. Inside a how-to, and inside an option's bottom sheet, a button acts only as Done (`next` / `continue`) or Close (`dismiss`); any other action there does nothing.

- **A Date Picker can pick a range of days.** `field_config.selection_mode: "range"` (date mode) draws a month calendar where two taps pick a range, joined by a bar in `field_config.range_color` (unset: `highlight_color` at 20%). The answer is `<field_id>` = `start/end` (`2026-11-07/2026-11-15`) with `<field_id>_start`, `<field_id>_end` and `<field_id>_days` (both ends included); until both ends are picked `<field_id>` is unset. Tapping the month and year opens a list of years to jump to.

- **A linear style for the measurement wheel picker.** `measurement_style: "linear"` draws a vertical slider on the left, filled from the bottom (the unit's `min`) to the value, with the value and its unit on the right — the simplest height picker. With one unit the unit is locked on screen. A tap or drag picks the value under it, snapped to the unit's step, and the interaction fires when the finger lifts; the slider is adjustable with VoiceOver/TalkBack. Sizes: `linear_height` (240), `track_width` (8), `thumb_size` (28); `thumb_color` defaults to `needle_color`.

- **A button can depend on other elements on its screen.** `field_config.cta_dependencies` lists
  `{ block_id, condition }` entries (`answered`, `all_selected`, `min_selected` with `count`, `correct`, `equals` with
  `value`). Until every one holds the button is inactive (a tap does nothing) and draws in `cta_disabled_bg_color`, or its
  own colour faded; then it draws in `cta_enabled_bg_color` and acts. An entry naming an element not on the step holds.
- **A Select that advances on the pick can ask first.** `field_config.advance_confirm: true` beside `auto_advance` opens
  a dialog (`advance_confirm_text`, default "Are you sure?") before the step moves on; its confirm button
  (`advance_confirm_yes`, default "Yes") advances, and its cancel button (`advance_confirm_no`, default "No") stays with
  the pick kept.
- **A Select can say whether the pick was right.** `field_config.correct_values` marks the correct option(s); once
  the user has answered, `feedback_correct_text` (default "Correct!") in `feedback_correct_color` (default #16A34A) or
  `feedback_wrong_text` (default "Not quite.") in `feedback_wrong_color` (default #DC2626) shows under the options. A
  multi-select is judged once as many options are picked as are marked.
- **`animated_image`: one long image scrolling in a seamless loop.** Set `image_url`, `height` (the visible height; the block fills the width), `corner_radius`, `alt`, and in `field_config` `scroll_direction` (`left`, `right`, `up`, `down`) and `scroll_speed` (points per second, 1–400, default 30). The image fills the block across the scroll direction and repeats along it, so the loop never jumps.

- **A block's background can reach past it on each side.** `field_config.background_bleed_top`, `background_bleed_bottom`, `background_bleed_left` and `background_bleed_right` take `"edge"` (reach the screen edge on that side) or a number of points (up to 400). The block's content stays where it was; only the background moves. Left and right still follow `background_full_bleed`, and an authored value wins over it. Set from the console on Multi-buttons: to the edges for a group at the bottom of a screen, by a set amount for a group in the middle.
- **The SDK tells AppDNA when a user declines analytics.** Declined users' events never leave the device, so the
  server could not honour the decision on messages it sends itself. The SDK now sends one small consent signal
  (`POST /api/v1/ingest/consent`: the device's anonymous ID, the user's ID if known, the decision and a timestamp)
  when the decision is set or changes, when the user changes while analytics is declined, and once at each launch
  while analytics is declined. A failed signal is retried up to three times, then at the next launch; an
  acknowledged one is not sent again. `setConsent` called before `configure()` is now kept and applied when the SDK
  configures. A signal not yet acknowledged at `shutdown()` is not retried after it; it is sent again at the
  next `configure`.

- **A plan's savings figure is computed from the prices drawn.** Write `{{savings_percent}}` in a plan's `badge` or `savings_text` ("Best value – save {{savings_percent}}"). The SDK fills it from the prices the paywall shows (the App Store's once it answers, the authored ones otherwise), per month and rounded down, and hides the text when no figure can be worked out. A typed percentage is drawn as written.

- **Onboarding flows and surveys can be asked for by name.** `presentOnboarding(placement:)` and `surveys.present(placement:)` show the item whose placement matches, set in the console. Several flows can share a name: higher audience priority first, then a targeted flow before a catch-all, then lowest id. `false` when nothing answers the name.

- **The date wheel is drawn by the SDK.** A `date_wheel_picker` wheel's selection band is `highlight_color` at 10% opacity, its columns follow the locale's date order, and `picker_mode: year` answers a single year as four digits. Its rows stay inside the wheel and fade at its top and bottom edges while it scrolls. Calendars the wheel cannot number (for example Japanese eras) keep the system wheel.

- **A stacked option's title can carry links and coloured words.** `label_markdown` on an option draws inline markdown: `[Terms](https://example.com)` is a link in the block's `option_link_color`, `[word](color:EE6885)` colours a word, and `label` stays the stored answer.

### Added

- **A placement can be a name of your own.** A paywall's `placement` may be any name you set in the console, and the app asks for that exact string. When several live paywalls answer one placement they are now tried in a fixed order, the same on every launch: highest priority, then a paywall with audience conditions before one without, then lowest paywall id. Before, a tie went to whichever came first in memory.

- **A navigation rule can route by the button pressed.** A rule that compares the reserved answer key `__button_pressed` to
  a button's id matches the press that left the step. The press is seen only while the rules are evaluated, and never reaches
  the responses, the hook or a webhook.

- **A Select can move the user on when picked.** `auto_advance: true` on an `input_select` advances the step on the pick
  (a multi-select: on the pick that reaches `field_config.max_selections`), through the step's own `next`, so a screen with
  only a Select has a way forward.

- **A toggle's settings.** A standalone `toggle` reads `field_config.toggle_on_color`, `toggle_label_color` and
  `toggle_description_color`, and `toggle_action` names the element interaction your app receives, with `"true"` or
  `"false"`, when the user switches it.

- **A flow-wide background.** `settings.background` on an onboarding flow (the same shape as a step
  background: colour, gradient, image, Lottie or Rive) is drawn by every step that sets no background of
  its own. Before, a step without one drew `systemBackground`, so a theme had to be repeated on every step.

### Fixed

- **`app_open` is tracked on a cold launch too.** It was tracked only when the app returned from the
  background, so a user who opened the app from cold never sent it: journeys and funnels that start or wait on
  `app_open` missed every cold launch. It is now tracked once per foreground entry: on a launch with UI and on
  each return. A scene-based launch that also posts `willEnterForegroundNotification` still sends one, an app
  launched in the background sends it when its UI first appears, and a `shutdown()` and `configure()` inside one
  foreground sends none. No properties, as before. A cold launch no longer rotates the session twice when the
  scene lifecycle also posts the foreground notification.

- **Time and date-and-time answers work in the app's time zone.** Set in the console under Settings → Apps (UTC
  unless changed), it is the zone a `time` or `datetime` wheel shows and takes, and answers are stored with its offset:
  `2026-11-10T15:03:00+01:00`, `15:03:00+01:00`. A drawn `{{responses…}}` shows them as `2026-11-10 15:03` / `15:03`.
  They were UTC instants in the phone's zone; those, and Android's older `HH:mm` shapes, are still read.

- **No faint copy of today's date near a date field.** The hidden picker that warmed UIKit up drew its selected row.

- **Tapping a row of the date wheel selects it.** Only a drag moved the wheel before.

- **The date wheel opens inside its bounds.** With no default and no answer, and today outside `min_date`/`max_date`,
  the band shows the nearest allowed day instead of today's month and day against the first year.

- **The date wheel's other rows read on a dark step.** With no wheel colour authored, the rows above and below the band
  take their ink from the surface behind the block. They drew near-black on a dark step.

- **A date-only `date_wheel_picker` answer is the date on the wheel.** It is stored as `yyyy-MM-dd`, as on Android, in
  every time zone. It was an ISO 8601 instant of local midnight, which east of UTC carried the previous day's date into
  templates, your app and webhooks. An answer saved that way is still read back as the day it was picked.

- **A warning banner draws one background.** `block_style` (the console's Design panel) now styles the banner's card:
  its background, border and corner radius replace the banner's defaults instead of drawing a second layer behind it.

- **An archived, unpublished or deleted flow, paywall or survey stops showing.** After a config fetch, every
  onboarding flow, paywall and survey the server no longer lists is dropped from memory and from the cached
  config, so it does not come back after a restart. An empty list means none are live. A failed fetch
  (offline, an error) removes nothing. Before, a device kept serving every one it had ever fetched.
- **A nested block draws its container style.** `container_bg_color`, `blur_background` and the other
  `container_*` keys of a block inside a row, stack, multi-buttons or section background were not drawn on iOS
  (only top-level blocks got them); Android drew them. Both now resolve them through one shared rule.
- **Push tokens name their user.** The token registration now sends the device's anonymous ID and, once
  `identify` ran, the user ID, and registers again after `identify` and `reset`. The server stored every SDK
  token without a user, so a push to a user, a list or a segment reached no SDK device.
- **A gallery title is readable on a light step.** A `media_gallery` title with no `gallery_title_color` was
  white everywhere; it now follows what is behind the gallery (dark on a light step, white on a dark one).
- **A multi-pick dropdown is readable on a dark step.** Its placeholder, picked labels and chevron were the
  system text colours, near-black on a dark step in a light appearance; they now follow the field's own fill,
  else what is behind it.
- **A row's fill is read through one shared rule.** `field_config.bg_color` at `background_opacity` (clamped to
  0–1, multiplying the colour's own alpha) is resolved the same way on both platforms; no visual change on iOS.
- **Specific colours win over a Typography style.** A selected plan's `selected_text_color` and a plan's own
  `price_color` did nothing when the plans section also styled the name, price, trial or feature text, and a
  survey's `question_text_style` without a colour drew questions in the system text colour instead of the
  theme's `text_color` (dark on a dark survey). The specific colour now reaches the text, as on Android.
- **A styled button's label keeps its colour.** A button with a Typography `style` drew its label in the
  system text colour (near-black in a light appearance) whatever its variant or `text_color` said, so on a
  dark button it was unreadable. The label is now `text_color`, else `style.color`, else the variant's own
  colour (white on a filled button, the button colour on `outline` and `text`), as on Android.
- **An unstyled warning banner is readable on a light step.** A `warning_banner` with no `text_color` drew
  its message and subtitle white on its translucent tint, which on a light step measured about 1.1:1. They
  now take their ink from what is behind the banner (dark `#111827` on a light step, white on a dark one), or
  from the banner's own `bg_color` when it sets one.
- **Option labels and summary headlines are readable on any step.** An unstyled option label in a Select
  (options without their own fill) and a `summary_screen` headline with no `text_color` take their ink from
  what is behind them; before, labels were dark on a dark step and the headline white on a light one.
- **Unstyled rich text and lists are readable on dark screens.** A `rich_text` or `list` block with no colour
  takes its ink from what is behind it, as text does; before, it was dark on a dark step or fill.
- **An unregistered custom view no longer shows its debug key to users.** A `custom_view` block whose
  `view_key` the app has not registered drew the literal `[view_key]` whenever it had no `placeholder_text`.
  A release build now draws the authored placeholder image or text, and nothing when neither is set (the
  missing key is logged); a DEBUG build still shows `[view_key]`.
- **Text on a pale gradient is readable.** Text nobody coloured (headings, text, input labels and typed
  text, the back / close / Skip controls) is drawn dark on a gradient whose every stop is light. It was
  drawn white on every gradient, so on a pale one it disappeared. A gradient with any dark stop keeps
  white text, and Google's logo is unchanged.
- **The paywall guarantee badge draws its shield.** The default symbol was `shield.checkmark.fill`, which
  is not an SF Symbol, so the badge drew no icon at all. It is `checkmark.shield.fill` now, and the old
  spelling is read as that symbol.
- **In-app message buttons open their link.** A CTA's link is read from `cta_action.url` and also from
  `cta_action.value`; the action type `url` reads as `open_url`; and a `cta_action` written as a bare string
  no longer stops the whole message from decoding. Before, a CTA saved as `{type, value}` (the shape the
  console writes) only dismissed the message.
- **Unstyled headings and text inside a container follow the container's fill.** A heading or text with no
  colour inside a dark row or section background is drawn light, as on Android; before, iOS judged it by the
  step behind the container.
- **An imported loading animation draws its variant.** An `animated_loading` block that sets `variant` instead
  of `loading_variant` now draws that variant, as on Android; before, iOS drew the checklist.
- **Text inside a zoned section background is readable.** Unstyled text in a `section_background` takes its ink
  from the zones behind it (one zone: its colour; several: any dark zone means light text). Before, it took the
  step's background, so it could be dark on a dark zone.
- **The rating block stores its answer.** A `rating` block's selection is stored at its `field_id` (else its id),
  so it is a response, a routing input and a required-field value, as on Android; VoiceOver can also set it
  by swiping up or down. Before, iOS kept it on screen only.
- **Multi-buttons no longer draws a button your data hid.** A child the author set to hide when its list is
  empty is left out, as in a Row or Stack and as on Android; before, iOS drew it.
- **Onboarding image alt text is set in the Console**, in the image block's new "Alt text" field, and read
  out as the image's accessibility label. A blank value is now announced as "Image", as an unset one is
  (it was announced as nothing).
- **Paywall images use their Alt Text as the accessibility label.** The Console's "Alt Text" on an image
  section (`alt`) is now read out by VoiceOver; before, it was saved and ignored.
- **In-app messages honour "Allow Dismiss" and "Dismiss Delay".** With dismissal off, a message draws no
  close button or dismiss text and ignores a tap on its backdrop; with a delay of N seconds, the close
  button appears after N seconds and the message can't be dismissed before then. The CTA and the secondary
  button keep working, and a message with neither stays dismissable, so the user always has a way out.
  Applies to banner, modal, fullscreen and tooltip messages. Before, the SDK always showed the close button.

## [1.0.85] — 2026-11-03

Security update: the SDK requires Cloud Firestore 12.19.3 or later. **Rebuild and republish your app** after
updating; an installed build keeps the certificates it was built with.

### Security

- Firebase reported that Cloud Firestore's Apple SDK compiles in TLS root certificates that trusted intermediate certificate authorities whose private keys were compromised (eMudhra, revoked on 17 October 2026). A network attacker holding such a certificate could impersonate the Firestore servers to an app built with an older Firestore. Firestore 12.19.3 removes them; no 11.x release has the fix.
- CocoaPods: `FirebaseFirestore` `>= 12.19.3, < 13.0` (was `>= 11.0, < 13.0`). Swift Package Manager:
  `firebase-ios-sdk` `12.19.3..<13.0.0` (was `from: 11.0.0`, which resolved the unpatched 11.x line). If your app
  pins Firebase below 12.19.3, raise it; resolution fails rather than building against a vulnerable Firestore.

## [1.0.84] — 2026-11-03

Paywalls show the App Store's own price, billing period and free trial. Location fields can search
with Google as well as Mapbox. Lottie and Rive animations render for real. Two new delegate methods
let a host observe every tracked event and every piece of published config the SDK had to drop.

### Added

**SDK and host API**

- **`AppDNA.isReady`**. Answers whether `configure()` has finished. A `present…` call
  made before then used to return `false` with "Onboarding flow not found" (or no log at all),
  which sent integrators to check a flow id that was fine; the log now says the SDK is not ready
  yet. A bundled config with no section the SDK recognises now logs a warning naming the keys it
  found.
- **`AppDNALifecycleDelegate.onConfigurationIssue(surface:id:detail:)`**. Called when part
  of a published flow, paywall, survey or message cannot be decoded and is dropped while the rest
  still renders. `detail` carries the coding path and the reason. The SDK also tracks
  `sdk_decode_dropped` with the same values and logs the detail at warning level. Each distinct
  problem is reported once per process.
- **`AppDNALifecycleDelegate.onEventTracked(name:properties:)`**. Called for every event the
  SDK tracks, right after it is queued, so you can forward AppDNA analytics into your own pipeline.
- **`LocationData.mapbox_id` and `LocationData.place_id`**. Set on an answer resolved from
  a tapped Mapbox or Google suggestion (see Location fields below).

**Paywalls**

- **Prices come from the App Store**. A plan shows StoreKit's localized price for its
  product, in the user's own currency. The authored `price_display` is used whenever the store
  cannot answer, and a plan with `use_store_price: false` always shows the authored price.
  `paywall_view` now fires after the price lookup and carries `price_source` and
  `store_prices_resolved`.
- **Billing period and free trial from the App Store**. A plan that authors no period
  shows the store's period next to its price, phrased in the ten languages the console can
  localize into (English otherwise). The trial line uses, in order: `trial.label`,
  `trial_duration`, `trial.duration_days`, then the store's introductory free trial, shown only
  when the user is eligible for it. An ISO duration such as `P7D` is now phrased ("7 days free
  trial") instead of printed.
- **A plan's `period` is drawn**. It is a console field now and iOS renders it beside
  the price, as Android does.
- **Any section can be pinned to the bottom zone** with `zone: "bottom"`. Pinned
  sections sit above the purchase button in authored order. If the pinned group would take more
  than 55% of the screen, every pinned section except the purchase button goes back into the
  scrolling body.
- **Per-element container style**. An element's `element_style` (border,
  radius, padding, opacity, shadow) is now drawn on plan labels, prices and badges, feature items,
  header title and subtitle, legal text, the purchase button, the restore link, reviews,
  testimonials, icon grids and social proof. It used to be dropped.
- **`tab_groups` plan layout**. It used to fall back to a vertical stack.
- **Countdown variants and styling**. A paywall countdown draws its `variant`
  (`digital`, `circular`, `flip`, `bar`) as the onboarding countdown does, and honours
  `label_font_weight`, `digit_font_size`, `digit_font_weight` and `text_color`. Unset keys draw as
  before.
- **Plans draw in `sort_order`**. A plan without a rank keeps its position.
- **A purchase button on a multi-plan paywall names the plan it will buy**, for
  example "Continue — Annual", so a plan tap the scroll view swallowed can no longer lead to a
  silent purchase of the previous plan. A single-plan paywall, a plan's own `cta_text`, and a
  label that already contains the plan's name are left alone. Set `cta.name_plan: false` to keep
  your text exactly, or `cta.plan_format` (`{cta}`, `{plan}`; translatable) to word it.
- **`onPaywallAction` is called**. iOS never called it. It now reports `ctaTapped`
  at the tap (also when the tap cannot proceed), `planChanged`, `linkTapped`, `custom` for an
  authored action the SDK does not recognise, and `featureSelected` when a feature row is tapped.
- **Social proof draws its caption and author**: the `app_rating` variant's `text`,
  and `author_name` wherever it is set.

**Onboarding**

- **Steps that advance without a button**. `auto_advance_seconds` (0.1–60) advances
  the step after a delay; `wait_for_host: true` marks a step your app advances, so it never times
  out; `tap_anywhere_advances: true` advances on any tap a child element does not handle. All
  three go through the same advance as Continue (rules, events, required fields).
- **`skip_to_step`** sets where Skip goes.
- **`dismiss_button_style`** styles the ✕ that closes a flow: glyph, size, colour,
  background, radius and inset. The tap target stays 44×44. Unset keeps today's look.
- **Store reviews**. `request_store_review: true` on a step asks iOS for the review prompt as
  the step appears; a button with `action: "rate_app"` opens the App Store's write-review page.
- **The flow's Celebration Effect is drawn**, on its first step (`on_appear`) or on every
  advance (`on_step_complete`).
- **Lottie and Rive animations render**. They used to draw a placeholder box
  with the animation's file name. Both `.json` and `.lottie` files load. A Rive `rive_inputs` map
  is applied once the state machine has loaded (`bool` → boolean input, number → number input,
  string → trigger). **The SDK now depends on `lottie-ios` 4.6+ and `RiveRuntime` 6.x** (SwiftPM
  and CocoaPods), which adds roughly 3–5 MB to an app.
- **Sign in with Google draws Google's official mark** instead of a bold "G", on a
  white chip when the button's own fill is too dark for it.
- **Info banner options**: `banner_hide_icon`, `banner_icon_align`, `banner_title_color`,
  `banner_subtitle_color`, a link (`banner_link_text`, `banner_link_url`, `banner_link_color`,
  `banner_link_size`), and an uploaded icon (`banner_icon_url`, `banner_icon_size`). Defaults draw
  the banner as before.
- **Form fields honour their authored style**: border, focus-border and background
  colours, corner radius, `error_border_color` (while the field is in error), `font_weight`, and
  `field_style.font_size`. A field with no style keeps the system look.
- **`min_length` and `validate_format` are enforced** on text and URL fields.
- **Category rows and live conditions**. `input_select` with `display_style:
  "bubble_scroll"` draws one horizontally scrolling row of pills, opening on its first option. A
  block's `visibility_condition` can name a field on the same step and reacts as it changes. A
  Segmented block honours its `display_style`.
- **A dropdown-style Select can be multi-select.** With `multi_select`, the default dropdown is a
  multi-pick menu: each pick toggles that option, a check marks each picked option, and the field
  shows the picked labels in pick order. The menu closes after each pick. The answer is a list, the
  options are recorded for `{{selected.<field_id>.<n>.…}}` in pick order, and `max_selections` caps
  the picks, exactly as in the list styles. Before, a dropdown stored one value whatever
  `multi_select` said.
- **A media gallery can carry a title** (`gallery_title`, `gallery_title_color`).

**Location fields**

- **A tapped suggestion is resolved once more through AppDNA's proxy**. The stored answer
  is what that lookup returns and carries `mapbox_id` or `place_id`. A tap that cannot be resolved,
  or a step that moves on while it is resolving, stores the typed text.
- **Google as a location-search provider**. With a Google key under Settings >
  Location search, the dropdown shows the Google Maps logo at the top of its list, directly under
  the field (so it stays on screen with the keyboard up), a field holding a Google answer keeps
  the logo in view with it (on a short screen, such as landscape, the step scrolls them above the
  pinned buttons together, and stops as soon as the user scrolls the step), and a step that displays a Google answer draws a small "Google Maps"
  credit (an option's bottom sheet draws its own). Where an answer is stored or sent rather than
  shown (an option's value, a default value, a link or media URL, a header, and any template on a
  paywall, message, survey or push) the user's typed text is used. Editing a selected Google
  answer restarts from the typed text. See the onboarding docs for the full rule.

**Surveys, push and events**

- **Likert questions render**. They used to show the question over empty space.
- **`push_dismissed` on iOS**. Every AppDNA push now gets a notification category
  with a dismiss action, so swiping a push away is reported, and never counted as a tap. The
  button-less category is registered at `configure()`.
- **`store_listing_opened` carries `store`** (`app_store` / `google_play`), a property both
  platforms send.

### Changed

- **Unstyled text follows the step's background**. Text, headings, field
  labels, typed text, placeholders, the cursor, the password field and the back / close / Skip
  controls default to light ink on a dark, gradient or image step, and stay dark on a light one.
  They used to follow the phone's appearance, so a dark-mode phone drew white text on a white
  step. Authored colours still win.
- **A paywall's colours follow its document, not the phone**. Text, icons,
  dots and tiles nobody coloured are read off the page background. They used to use system
  colours, so the same paywall drew differently in light and dark appearance, and a carousel or
  reviews carousel on a white page could be blank.
- **Store reviews are never pre-screened**. If any branch of a survey asks for a review,
  every respondent who finishes is eligible and the OS decides the rest; the respondent's own
  branch still runs. `review_prompt_accepted` and `review_prompt_declined` are no longer sent,
  because neither store reports the outcome.
- **A survey trigger's unknown `frequency` means `once`**, the documented default.
- **Date-picker range messages** now read "Date is before the earliest allowed date" / "Date is
  after the latest allowed date", matching Android.
- **Markdown outside the supported subset is converted, not printed**: `# Heading`
  draws bold, `> quote` italic, `- item` as "• item", a table row as "a · b", and inline code
  without its backticks.
- **The location field's return key reads Search** on the form step, as it does on the content
  block.
- **A user trait counts as present only when it holds a non-null value**, in audience
  rules, matching the server.

### Fixed

**Paywalls & billing**

- **A failed purchase leaves the paywall usable**. A tap on the purchase
  button while the failure banner is up buys again; only a tap on the banner hides it (every tap
  used to just hide the banner). The banner's retry runs the purchase button's own purchase; it
  used to only hide the banner. An empty message or retry text counts as unset.
- **The particle effect fires on its authored trigger**: `on_appear` when the paywall
  shows, `on_purchase` once a purchase has succeeded. It used to start on the purchase-button tap
  and keep running over a payment-failed message.
- **A purchase button that cannot buy is disabled and dimmed**, as on Android.
- **A plan's own `cta_text` reaches the paywall's root purchase button**.
- **Plan rows report their selected state to VoiceOver**.
- **A paywall is presented from whichever screen is on top when it opens**. A presentation
  UIKit refuses is reported through `onConfigurationIssue`.
- **A named feature icon draws**. `icon: "check"` drew nothing because it is not an SF
  Symbol name.
- **The divider's label draws its `label_bg_color`**, as on Android.
- **The close button no longer covers the header title**. The header reserves
  room for it; a legacy `dismiss.type: "swipe"` reserves none, as on Android.
- **A countdown's digit chip is visible on a light page**.

**Onboarding**

- **A button with an action the SDK does not recognise (for example `continue`) advances with the
  step's answers**. It used to advance and discard them.
- **Coming back to a question step shows the options the user chose**, with Continue enabled.
- **A dropdown-style select opens the picked option's bottom sheet** and records the pick for
  `{{selected.…}}`.
- **A multi-select field's stored value draws and records the same way on iOS and Android.** A list
  counts as the selection only when every element is a String. A single answer, a number or a list
  holding one (`[1]`, `["a", 2]`) draws nothing checked, also when a host writes it mid-step, so the
  next tap starts from an empty list. A selection on a host-data-scoped Select is pruned only when it
  is such a list.
- **A single-select field and a chips field follow the same rule when a host writes a value mid-step.**
  A single-select Select draws no row checked when its stored value is not a String (a host-patched
  `2`); it kept drawing the previous pick. Chips draw a list only when every element is a String, and a
  lone String as one chip; a `[1]` or `["a", 2]` patch kept the previous chips drawn, so the next tap
  toggled them back into the answer.
- **`{{onboarding.<step>.<field>.city}}` resolves**. A token now walks into a structured
  answer to any depth.
- **A circular countdown's ring sweeps**. It sat at 75% for the whole countdown.
- **A Multi-buttons border colour draws a border, and `background_full_bleed` reaches the screen
  edges**.
- **The Location content block honours its settings**. It now searches through
  AppDNA's proxy like the form-step field, so Location Type, bias country, language and minimum
  characters apply (it searched Apple's place index for addresses from the first keystroke), and
  its answer includes `state_code` and the place's time zone. A type the proxy does not accept is
  dropped instead of returning no suggestions. A suggestion no longer reads "Kyoto / Kyoto, Japan".

**Surveys**

- **An emoji answer's sentiment is read against the question's own scale**. Answers on the
  console's default scale or any custom scale were neutral, so `on_positive` / `on_negative`
  follow-ups never ran.
- **The feedback form appears after a negative answer**. It was presented on the survey
  sheet while it was being dismissed, so it never showed.
- **`feedback_form_dismissed` is recorded when the form is taken away with its presenter**, with a
  new `reason`.
- **A choice option with an icon object is shown, and draws its icon**. The whole option
  used to be dropped.
- **A survey trigger's `neq` condition is no longer inverted**; `in` and `not_in` are implemented.
- **A review request spends quota only when the prompt is actually requested**. With no
  active window scene it used to count, and report, a prompt StoreKit was never asked for.
- **A survey skipped for its love-score or minimum-sessions rule says so** in the debug log.

**Identity, targeting & config**

- **`identify` no longer crashes on a non-JSON trait**. A `LocationData`
  trait is sent as its answer map; any other non-JSON value is dropped with a warning. A `nil`
  trait is kept as JSON null, and `{{user.x | fallback}}` takes its fallback for it.
- **An audience operator the SDK does not implement matches nobody**. It used to match
  every user. `not_exists` is implemented.
- **One wrongly-typed field no longer drops a whole flow, paywall or survey**. The
  field is ignored and reported, and the rest renders.
- **A colour the SDK cannot parse is transparent**. A six-letter CSS name such as `orange`
  drew opaque black.
- **A deferred deep link survives a failed first lookup**. A launch with no network used to
  lose the link for good; up to four failed attempts are retried on later launches.
- **The SDK advertises only gzip**. It also offered `deflate`, which it cannot decode.

### Removed

- **Inert config fields**: `PaywallConfig`'s `affectsPrice`, `ContentBlock.justify`,
  and the Lottie `lottie_json` / `color_overrides` keys. None of them was drawn; use `lottie_url`
  and `row_distribution`. A published document that still carries them decodes as before.
