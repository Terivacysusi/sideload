# Architecture

The two existing target identifiers, iOS 17 floor, signing-disabled build and embedding check are retained. The containing app and widget compile Shared. App edits the library. The widget extension owns its configuration query, timeline and completion intent. The provider looks up a preset by stable ID. Automatic resolves at timeline creation.

## Shared state

Build 3 found no App Group after signing. The user confirmed Build 4's widget and app agreed on the widget-written revision via a matching Keychain access group. The device-specific workaround is experimental. Signing.swift reads only the two local XML entitlement slots to find a common identifier. It does not grant permissions. Security enforces real access. Unsupported signatures, a different signing identity and revoked access can prevent access. No silent fallback to private databases.

Bridge uses generic password items in a dedicated service with synchronization disabled, accessible after first unlock on this device. Other processes entitled to the same group may be able to read them. Never store credentials here. Keychain is intended for small items. Test performance, sharing and retention on the signed phone before relying on this design.

Store stages immutable binary plist chunks when the library exceeds the inline limit, publishes a small index with a revision-specific label and retries collisions. It checks the expected old label in SecItemUpdate. Concurrent paths have tests against a substitute boundary, not the iOS security daemon. Interrupted writes can leave orphaned blocks. Photos use separate immutable IDs with verified 3000-byte blocks and a size record written last. Widget JPEG data is capped at 240000 bytes. Saving an edit publishes the new reference before discarding unused photos. App originals live in protected Application Support files. Replaced images are removed once unreferenced. JSON backups include only the resized copies.

The widget uses a downsampled foreground photo. The system may change appearance in tinted or accessory modes. The shared SwiftUI canvas handles normalized framing and effects. No animated background. App and widget derive streaks from local Gregorian day keys. Yesterday keeps a streak alive through today. Stale day intents are ignored and desired values are idempotent. Entries cover now and next local midnight, plus system-managed refresh. The app reloads on activation and significant time changes.
