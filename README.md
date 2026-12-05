# Temp Wallet

An offline-first temporary wallet Flutter app for screenshots, PDFs, tickets, passes, receipts, and copied notes that auto-expires after 7 days (or 24 hours after a future event ends).

## Features
- **Up Next Priority Section:** Automatically extracts event dates/times (e.g. movie showtimes, boarding times) and surfaces imminent items at the top with a live countdown.
- **Offline Vault:** Copies imported screenshots and PDFs into local app storage (`sqflite` + local vault directory) so they load instantly in dead-zone venues.
- **On-Device Extraction:** Uses `google_mlkit_text_recognition` + `google_mlkit_barcode_scanning` for offline OCR and QR/barcode detection, and `syncfusion_flutter_pdf` for PDF text extraction.
- **Ticket Mode:** Opens full-screen at max screen brightness (`screen_brightness`) and renders a crisp QR code when detected, restoring normal brightness on exit.
- **Zero-Friction Capture:** Import from Gallery/Files, 1-tap Clipboard Paste / Quick Note, or share directly from other apps via the OS Share Sheet (`receive_sharing_intent`).
- **Auto-Expiry & Swipe-to-Toss:** Auto-cleans expired unpinned items on launch/resume, with options to **Pin**, **+7 Days**, or **Toss** (with Undo).

## Running
```bash
flutter pub get
flutter test
flutter run
```

## iOS Share Extension Note
Android Share Sheet intent filters are already configured in `android/app/src/main/AndroidManifest.xml`, and `ios/Runner/Info.plist` includes photo/camera permissions and URL scheme config. To enable receiving shares from other iOS apps via the iOS Share Sheet, open `ios/Runner.xcworkspace` in Xcode on macOS and add a **Share Extension** target per the `receive_sharing_intent` setup guide.
