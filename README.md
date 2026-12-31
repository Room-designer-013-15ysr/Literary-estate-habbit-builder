# The Literary Estate

A native SwiftUI iPad habit game targeting iPadOS 18.0 and later (arm64).

## Build
1. Create a GitHub repository, then upload Estate.swift and .github/workflows/build.yml, preserving the path.
2. Open Actions → Build iPad IPA → Run workflow. The workflow uses the macos-15 runner and Apple’s iPhoneOS SDK to compile the app.
3. After success, download the LiteraryEstate-IPA artifact, unzip the outer archive, and use LiteraryEstate.ipa with your preferred authorized IPA installation method. It is ad-hoc signed, not App Store signed; a sideloading utility may need to sign it. No iPad runtime test has yet been performed.

## Game
- Earn Quills by completing custom morning, daytime and evening quests. Some require a camera image; self-confirmation is available for private habits.
- Completion and evidence remain in the app's local Application Support directory; GitHub holds only source/build artifacts. The app does not access photo-library imports.
- Routine bonuses: 20 Quills for each completed morning/evening routine and 50 for all daily quests.
- Missed quests cost 5 Quills each, plus 20 when fewer than half were done, capped at 30 per day. Penalties begin Jan 1, 2027 and settle the next time the app opens. Planned rest/illness days have no penalty; the balance cannot go below zero.
- Rooms unlock by calendar month during 2027. Choose a room and buy furnishings/collectible books. On surprise days items cost half their normal price, rounded up to whole Quills. Sales are derived from the device date and a per-install seed, so reopening cannot reroll them.
- Photo timestamps use the device clock, not a trusted online service; this does not prevent clock tampering or staging. Images remain private on-device. Deleting the app may delete the ledger and evidence. No sync or server storage is configured.
- The first release uses illustrated system symbols for furniture and books rather than photorealistic room rendering.

The project is intentionally buildless from the local Linux environment; GitHub's macOS build is the compilation check.
