# Qart

QR table ordering and a live menu for restaurants, cafes, dhabas and food outlets.

- **Guests** scan a QR code and order from a web page. No app, no login.
- **The owner and kitchen** use a Flutter app for Android and iOS: live orders, sold-out switches,
  plate counts, table bills, kitchen tickets and QR standees.
- **Backend**: Firebase Auth, Firestore, Cloud Functions, Cloud Messaging, Storage and Hosting.

Payment is **pay at counter**. To add a payment gateway, start at
`backend/functions/src/payments.js`.

| Folder | Contents |
|---|---|
| `web/` | Customer web menu (plain HTML, CSS, JavaScript). Colours and spacing are in `theme.css`. |
| `owner_app/` | Flutter app. Theme is in `lib/theme/app_theme.dart`. |
| `backend/` | [Schema](backend/SCHEMA.md), security rules, indexes, Cloud Functions, seed script. |
| `store/` | Store listing text and icon. |

QR links look like `https://<domain>/r/<slug>?table=<no>`, or `?mode=takeaway`, with an optional
`&cat=<category>`.

## 1. Firebase setup (once)

1. Create a project at <https://console.firebase.google.com>.
2. Upgrade it to the **Blaze** (pay-as-you-go) plan. Cloud Functions and Storage need it. There is
   a free monthly allowance; set a budget alert.
3. Turn on **Authentication → Email/Password**.
4. Create **Firestore** in `asia-south1` (production mode), and turn on **Storage**.
5. Add three apps in Project settings: **Web**, **Android** (`com.iamhk10.qart`) and, for iPhone,
   **iOS** (`com.iamhk10.qart`).

## 2. Deploy the backend and web menu

Needs Node 22 or newer.

```bash
npm install -g firebase-tools
firebase login
cp .firebaserc.example .firebaserc        # put your project id in it
npm --prefix backend/functions install
firebase deploy --only firestore,storage,functions,hosting
```

If the CLI asks to let Storage rules read Firestore, say yes.

On Firebase Hosting the web menu reads its settings automatically.

**Vercel instead of Firebase Hosting:** fill in `web/js/config.js`, then import the repo in Vercel
with `web` as the root directory. The backend still runs on Firebase.

## 3. Demo restaurant (optional)

Creates `chai-junction` with 12 dishes (some sold out or limited), tables 01–06 and an owner login.
Download a service account key from Project settings → Service accounts. Keep it private.

```bash
cd backend/functions
GOOGLE_APPLICATION_CREDENTIALS=/path/to/serviceAccount.json \
  node scripts/seed.js --project <project-id> --email you@example.com --password '<password>'
```

Then open `https://<project-id>.web.app/r/chai-junction?table=01`. The demo table PIN is `1234`;
change it in the app.

You can also skip this and create your own restaurant in the app.

## 4. Run the owner app

Needs Flutter 3.50.4 or newer.

```bash
cd owner_app
cp firebase.env.example.json firebase.env.json   # fill in from Project settings
flutter pub get
flutter run --dart-define-from-file=firebase.env.json
```

`QR_BASE_URL` is the domain printed in QR codes. It defaults to `https://<project-id>.web.app`.
An owner can override it in **Settings → QR base URL**.

## 5. Release builds

### Android

Every update must be signed with the same key. Keep the keystore and its password backed up, and
never commit them. Put `qart-release.jks` and `key.properties` in `owner_app/android/`:

```properties
storeFile=qart-release.jks
storePassword=...
keyAlias=qart
keyPassword=...
```

```bash
flutter build apk --release --dart-define-from-file=firebase.env.json
```

Raise `version:` in `pubspec.yaml` for every release.

### Build on GitHub

Every push runs the tests and builds APKs (Actions → CI → artifact `qart-android`). For APKs that
work and can be published, add these under Settings → Secrets and variables → Actions:

- **Secrets:** `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
  `ANDROID_KEY_PASSWORD`
- **Variables:** `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_SENDER_ID`,
  `FIREBASE_ANDROID_APP_ID`, `FIREBASE_STORAGE_BUCKET`, `QR_BASE_URL`

Without the variables the APK only shows the setup screen. Without the secrets it is debug-signed
and must not be published.

### iOS

Needs a Mac, Xcode and an Apple developer account. In Xcode, set your signing team and add the
**Push Notifications** capability. Upload an APNs key in Firebase → Cloud Messaging. Set
`FIREBASE_IOS_APP_ID` and `FIREBASE_IOS_API_KEY` in `firebase.env.json`.

## New-order alerts: what to expect

- **App open:** the chime repeats until every new order is accepted or rejected.
- **App in background or screen off:** a high-priority push plays once. Android Doze and battery
  savers (common on Xiaomi, Oppo, Vivo, Realme) can delay or block it.
- **App force-stopped:** Android may deliver nothing.

On the kitchen phone, keep the app open and plugged in during service, turn battery optimisation
off for Qart, and keep the notification volume up.

## Tests

```bash
npm --prefix backend/functions test       # order logic, in memory
npx firebase-tools emulators:exec --project demo-qart --only auth,firestore,functions \
  "cd backend/functions && node --test --test-force-exit test/rules.test.js && node --test --test-force-exit test/e2e.test.js"
cd owner_app && flutter analyze && flutter test
```

The emulators need Java 25 and the rules tests need Node 24.

## Publishing

Listing text is in [store/STORE_LISTING.md](store/STORE_LISTING.md). The privacy policy is served
at `https://<domain>/privacy.html`.

## License

BSD-3-Clause. See [LICENSE](LICENSE).
