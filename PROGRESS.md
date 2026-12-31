## Dayframe build 14

Build 13 passed run 17 including Journal history edits and photo checks. The reference widget renders matched build 12. In the compact simulator, the floating button covered the fifth check-in. Build 14 places it beside the layout and menu controls in the header. The actual Home Screen appearance still needs confirmation.

## Dayframe build 13

The phone showed a recognizable grayscale photo and monochrome icons after build 12. This is consistent with Home Screen styling. Keep the foreground photo in full color and let iOS remove the fallback background. Compare standard Dark and Tinted on a signed phone. Verify the original app preview, check-ins, and photo retention. The simulator cannot reproduce the final Home Screen compositor.

Use Journal to switch between Day and Week. Check previous days, time filters, archived habits and the Progress tab. App calendar corrections apply to valid dates only. Widget actions remain restricted to the current day. The simulator uses synthetic habits to capture the interface.

## Dayframe build 12

Build 11 passed run 15. The 28-day medium Quad had matching gaps to within a pixel and completion lit its first square. Calendar, list and Quad simulator renders returned to their original pixels after undo.

A photo can appear gray on the phone. The cause is unconfirmed. Build 12 adds RGB checks through import, storage, crop and SwiftUI rendering plus a simulated replacement during a read. For device verification, compare the saved medium preview, Settings → Check and repair photos and the same pinned widget before and after completion. Compare regular and tinted appearances. Record whether the image loses color, vanishes, or the entire widget turns gray. Confirm crop, offline access and replacement without sharing private pictures.

## Dayframe build 9

Medium has a separate 28-day maximum and a default of four rows with seven days each. Test the first cell and change the slider while previewing Medium. Existing small and large settings are unchanged.
## Dayframe build 8

Run 10 passed for build 7. Build 8 adds a medium-only day order, isolated animation of the current cell, exact counts and an option to disable animation. Previous layouts retain their rows and columns. Simulator smoke checks include 17 days before completion, after completion and after undo. On the phone, check a medium Quad preset for a single top-left change, test undo, then verify placement after local midnight. Confirm the appearance with Reduce Motion enabled as well.
## Dayframe build 5

Physical verification pending. The build 4 app and widget matched after a widget write. The photo did not appear. Build 5 replaces the transfer and rendering paths. Use a nonprivate test photo.

1. Update in place. Check that Dayframe opens, that the build 4 habit history is present, and that no storage errors appear.
2. Rename the habit, add three more and configure two presets with different photos. Check each crop and all three preview sizes. Use Settings to check shared photos.
3. Add Habit photo twice. Use Edit Widget to pin Classic and Quad separately. Verify images, controls and cell chronology. Change a background and confirm that only its preset updates.
4. With networking off, complete and undo from both widgets and the app. Verify other copies, including on relaunch and after reboot and first unlock. Try rapid taps, midnight, a missed day and a time zone change.
5. Export a private JSON backup and test importing as copies. Test re-signing with the same account. Confirm retained history and widget images. Record failures separately from CI outcomes.


## Previous validation


Build 3 reported zero signed groups on both sides and a matching Keychain candidate. Build 4 tests actual access. Previous file stores remain untouched when the candidate is used.

Build 2 device report — Habit V2 visible, Widget only, Complete and Undo working. After completing again and restarting the phone the widget still displayed a one-day streak. The one-day streak also survived removal and re-addition. Applying a photo showed it only in the app. App and widget histories diverged. The earlier app result was App only. The widget is using private storage. Inspect the re-signed entitlements before attributing the cause to a specific signing step. Build 3 reports group overlap and keychain candidates without displaying identifiers. No automatic migration between stores.

Baseline f9ddd61 compiled and installed per the tester. Static widget visible. V2 build 1 compiled and installed. The app reported App only and the original counter worked. Four gallery pages remained after reboot with no visible Habit V2. Build 2 reuses the counter slot. Check for the build 2 label on both surfaces even if the gallery title remains cached.

1. In Actions check the history step, Xcode output and embedded extension separately. A waiting runner has no compiler result.
2. Extract GroupProbe-IPA and re-sign GroupProbe.ipa with Sideloadly, retaining app extensions. Use the existing account and identifiers. If signing or installation fails, record the exact error and use WidgetTest-IPA as the unsigned control. Avoid deleting the existing app.
3. Open WidgetTest V2. Add Habit V2 twice (small and medium). Record scope labels. Choose a local photo, apply, change text color. Both widgets must show the photo and matching App revision.
4. Close the app, tap Complete. Check both widgets, reopen the app and compare Widget revision, completion and streak. Undo in the app and repeat in reverse. Check that taps leave the Home Screen visible.
5. Replace the photo, enable airplane mode, terminate and relaunch, reboot and unlock, remove and re-add the widget, then re-sign in place. Record any lost data after each step. Observe a local midnight and next-day undo.
6. Record iOS version, artifact, signing outcome, scopes, revisions and observed delays privately. App only or Widget only fails sharing even if local persistence works. Matching Group labels alone are insufficient.

If a re-signed IPA is available, run python Tools/check_groups.py path-to-file.ipa locally. Compare both XML group lists with the requested group. This reads thin 64-bit binaries and does not verify signatures or provisioning. Never upload signed IPAs or profiles.
Build 5 passed run 8 on macOS including CLI tests, iOS compilation and extension packaging. Build 6 adds simulator-only tests of real Keychain calls in the app default group and synthetic layout renders. Actual Sideloadly app-to-extension sharing and WidgetKit behavior require the phone.
Run 9 built and packaged build 6. Six synthetic SwiftUI renders, simulator Keychain data and JPEG tests passed. User screenshot confirms Quad Heatmap on the phone with one-day streak. Build 7 spreads the cells evenly across the full quadrant from the supplied sketch. Photo assignment and both widget styles still require physical checks.
Build 10 includes square geometry tests for 1,290 combinations of count, dimensions and spacing. Compare the rendered before, after and undo fixtures. Device animation still requires confirmation.
Build 11 addresses uneven spacing seen on a device in build 10. Open the app once, confirm the two new presets appear, and pin them using Edit Widget. Check completion and undo using the calendar title icon and each list plus button. Verify the same habit changes in Quad and the app.
