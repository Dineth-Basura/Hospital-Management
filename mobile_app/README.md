# MediCare HMS mobile app

Flutter app for patients and hospital staff. It uses the same Spring Boot server, database and accounts as the web app in
`D:\Hospital Management System`; nothing on the server had to change.

## What it does

| Who | In the app |
|---|---|
| Visitor | Hospital home page, doctors and fees, departments, patient registration, donations, "Ask us" assistant |
| Patient | Book and cancel visits, pay (PayHere, cash code or bank slip), lab tests and PDF reports, prescriptions, documents, invoices (pay in cash at reception), profile |
| Staff | The same pages and permissions as on the web, for all seven roles |

Phones get a bottom bar with the four pages a role uses most, the rest is under **More**. The back button returns to the
previous page, pulling a list down reloads it, PDFs open inside the app, and slips and documents can be photographed.

## Run it

1. Start MySQL and the server (`RUN-HMS.bat` in `D:\Hospital Management System`).
2. **Emulator:** `flutter run`. The app finds the server on this PC by itself (`http://10.0.2.2:8080`).
3. **Real phone:** connect it to the same Wi-Fi as the PC, install the APK, press **Change server address** and enter the
   PC's address, for example `192.168.1.20:8080` (`ipconfig` shows it as *IPv4 Address*). If the phone cannot reach it,
   allow Java / port 8080 for private networks in Windows Firewall.

**From Android Studio only:** MySQL must be running. Pick **Pixel 4 XL** as the device, choose **HMS Server + App** in the run list
next to the green Run button, and press Run. It starts the hospital server and the app. **HMS Server** starts only the server,
**main.dart** only the app. The red Stop button stops them; closing Android Studio also stops the server. If the app opens before
the server is ready, press **Try again**. The phone shows in the **Running Devices** panel on the right; if it is black, press
the power button above it. The server entry runs `tool\run-server.bat`, which uses the built server: after changing
backend or website code, run `BUILD-HMS.bat` in the hospital project first.

Build an APK: `flutter build apk --release` -> `build\app\outputs\flutter-apk\app-release.apk`.
Add `--dart-define=HMS_SERVER=https://hms.example.com` to start with another server address.

`tool\build-apk.bat https://your-address` does both and updates `MediCare-HMS.apk`, the file the website's
**Download Android app** button sends. Without an address the app starts with the emulator's address.

## Security

* Passwords are never stored. The refresh token is kept in the phone's encrypted storage; app backups are off.
* Plain `http` is accepted only for addresses inside a local network. Any internet address must use `https`.
* Sign-out after 15 minutes without use, also when the phone was asleep or the app was closed. Signing out closes open
  documents and dialogs. Losing the connection does not sign anyone out.
* PayHere's page opens inside the app and card details are typed only there. The app never decides that a payment
  succeeded: it asks the server.

## Sign in with Google (patients, Android)

The app gets an ID token from Google and the server checks it, with the same rules as the web app. Google
recognises the app by the **Android** OAuth client "MediCare HMS Android" in the Google Cloud project of the web app
(Google Auth Platform > Clients):

* Package name: `com.medicare.hms_mobile`
* SHA-1 of the key that signs the app. For builds made on this PC:
  `5B:C6:C4:F0:0E:E3:0A:C3:1F:AC:43:96:EF:C2:CF:4B:C9:F9:D0:3C`. Another PC or a Play Store build has its own.

Its client ID does not go into the code: the app uses the web client ID the server sends. While the Google project is in
*Testing*, only its listed test users can sign in. The phone needs Google Play services.

## Not included yet

* **Sign in with Google on iPhone.** It needs an *iOS* client in the same Google Cloud project; the button is hidden there.
* **PayHere on a phone:** add the address the phone uses to *Domains & Credentials* in PayHere, next to `localhost`.
  The payment confirmation still needs the tunnel or API key described in the server's README.
* **iPhone:** the iOS project is prepared but can only be built and tested on a Mac.
* **Google Play:** the release build is signed with the debug key. Publishing needs your own signing key.
* The Poppins font is downloaded on first use; without internet the app uses the phone's own font.
* Push notifications (the bell inside the app works; the specification lists SMS and email as future work).

## Tests

* `flutter test`: address rules, back button, session handling, checkout, forms and formatting.
* `flutter test integration_test -d emulator-5554 --dart-define=HMS_SERVER=http://10.0.2.2:8090`: signs in as every role
  and opens every page on a device. It registers a patient, so point it at a server with a test database.

## Structure

`lib/core` settings, session, API client, routes, theme - `lib/services` one class per API area - `lib/models` -
`lib/features` pages by module - `lib/widgets` shared parts (`mobile_shell.dart` is the frame with the bottom bar).
The models, services and most pages come from the web app: when an API changes, change both.
