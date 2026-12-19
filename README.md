# EZZY Delivery — Flutter driver app

Flutter port of the React/Vite prototype in boxstory/Ezzy-Diver-App (commit a2e20bf). Same screens and flow: login, Assigned / Completed / Report tabs, task cards, proof-of-delivery photo, failure reason, postpone, About, Terms.

## Setup
```bash
flutter create . --project-name ezzy_delivery --platforms=android,ios   # generates android/ and ios/ folders; keep the lib/ here
flutter pub get
flutter run                                          # mock data, offline summary report
flutter run --dart-define=GEMINI_API_KEY=your_key    # AI-written report
flutter test
```

### Permissions (after `flutter create`)
- **iOS** `ios/Runner/Info.plist`: add `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`.
- **Android**: nothing extra is needed for image_picker. To open maps links on Android 11+, add a `<queries>` block for `https` intents in `AndroidManifest.xml`.

## Structure
- `lib/models/order.dart`: Order, OrderStatus, User
- `lib/services/api_service.dart`: the `ApiService` interface plus `MockApiService`. **Write a real implementation of this to connect your backend.**
- `lib/services/report_service.dart`: Gemini report, with an offline fallback
- `lib/state/`: Provider state for auth (session saved across restarts) and orders
- `lib/screens/`, `lib/widgets/`: UI

## Changes from the web version
- The login session survives app restarts (shared_preferences).
- The camera or gallery is used for proof of delivery, and native date/time pickers for postponing.
- Fixed: a postponed date no longer shows the previous day in timezones west of UTC.
- Fixed: changing status no longer erases the proof photo or failure reason.
- Postponed orders can be started again; in the web version they stayed stuck.
- The report works without an API key, using a local summary.

## Next steps for production
1. Write a real `ApiService` (REST, Firebase or Supabase) and use real auth tokens in place of the demo login.
2. Upload proof photos to storage, not just keep the local path.
3. Move Gemini calls to the server: a key built into the app can be extracted.
4. Add GPS (geolocator), push notifications (firebase_messaging) and offline caching.
