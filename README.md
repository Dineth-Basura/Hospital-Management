# MediCare HMS: Hospital Management System (v1)

Web application built from `Hospital_system.pdf`.

* **Backend:** Java 21, Spring Boot 4.2, Spring Security (JWT + BCrypt), Spring Data JPA, MySQL 8 (`backend/`)
* **Frontend:** Flutter web, Material, one shared colour palette and animation set (`frontend/`)
* **Database:** MySQL schema `hms_db`, created automatically on first start (`database/schema.sql` for reference)

## 1. Requirements (Windows)

| Tool | Version | Check |
|---|---|---|
| JDK | 21 or newer | `java -version` |
| MySQL Server | 8.x, running on port 3306, root password `password` | `mysql -u root -p` |
| Flutter SDK | 3.50 or newer (built and tested with 3.50.2) | `flutter --version` |
| Google Chrome | any recent | |

Maven does not need to be installed: the backend ships with the Maven wrapper (`mvnw.cmd`).

## 2. Run it

The whole system runs from **one server on http://localhost:8080**. Spring Boot serves the optimized
Flutter web app at `/` and the REST API at `/api`.

**Run in IntelliJ IDEA (Community or Ultimate):** start MySQL, open the project folder
(`D:\Hospital Management System`, or just its `backend` folder) and press the green **Run** button with **HMS Server** selected. The first
open downloads the server's Maven libraries once; after that, Run builds, starts the server and opens
http://localhost:8080. The web app is embedded in the server, so no Flutter build is needed.

**Or without an IDE:**

1. Start MySQL. The database `hms_db` is created on first launch.
2. Double-click **`RUN-HMS.bat`**. On the first run it builds everything, which takes a few minutes.
   It then starts the "HMS Server" window, waits until the server answers, and opens
   http://localhost:8080 in your browser.
3. After changing any code, double-click **`BUILD-HMS.bat`**. It makes the release build of the app
   (`frontend\build\web`), refreshes the copy embedded in the server (`backend\src\main\resources\static`)
   and packages the server. In IntelliJ, press Run again afterwards. Then close the "HMS Server" window and run `RUN-HMS.bat`
   again.

Manual equivalent:
```
cd frontend
flutter build web --release --no-web-resources-cdn --web-content-hash
cd ..\backend
mvnw.cmd -DskipTests package
java -jar target\hms-backend-1.0.0.jar
```

The server serves the web app from `../frontend/build/web` when that folder exists, otherwise from the copy
embedded in the server. To use another folder, set `HMS_WEB_DIR`.

If MySQL is not running, the server stops with one message saying so and how to start it (service `MySQL80`).
The `frontend\android` folder is only for a future Android app: IntelliJ does not import it, and running the
system needs no Gradle or Android SDK.
The app files are gzip-compressed and cached by the browser. A first visit loads in about 2 s and a
repeat visit in about 0.5 s (measured locally). Everything is bundled, so no internet connection is needed.

**Development mode with hot reload** (slower to load, shows layout errors):
`cd frontend` then `flutter run -d chrome --web-port 5000`. With the server running on 8080, the
debug app calls `http://localhost:8080/api`; CORS allows `http://localhost:5000` for this.

On the home page, **Book appointment** or **Sign in** opens the login page. After sign-in, each user
goes to the dashboard for their role.

## 3. Demo accounts

Every demo account uses the password **`Hospital@123`**. Change these before any real use.

| Username | Role | Lands on |
|---|---|---|
| `admin` | Administrator | Hospital-wide KPIs, users, audit log, all modules |
| `dr.perera`, `dr.fernando` | Doctor | Own appointments, consultations, lab results |
| `nurse.dilani` | Nurse | Ward/inpatient view, vitals, records |
| `reception` | Receptionist | Registration, appointments, front-desk billing |
| `lab.tech` | Laboratory staff | Lab request queue, sample collection, results |
| `pharmacist` | Pharmacist | Prescriptions to dispense, stock, expiry alerts |
| `accountant` | Accountant | Invoices, payments, revenue |

Users that an admin creates must change their password on first login.

## 3a. Accounts, registration and sign-up

Only patients can sign themselves up (**Register** on the landing page, `#/register`). Staff accounts are
created by an administrator; there is no public staff sign-up page.

**Staff accounts (created by an admin)**

1. Admin opens **Users & Roles → Create staff account** (or **Add user** on the dashboard).
2. They choose the role, enter the person's name and contact details, then either:
   - **Doctor**: specialization, licence number, department, consultation fee, qualifications, experience;
   - **Other roles**: job title and department.
3. They set a username and a temporary password. The person must change it at their first sign-in.
4. One transaction (`POST /api/users/staff`) creates the login, the staff (employee) record and, for a doctor,
   the doctor profile with a default weekly schedule (Mon–Fri 08:00–20:00, Sat 09:00–13:00, 20-minute slots).
   The doctor immediately appears in **Doctors**, in the appointment booking dialog and in the patient portal.
   If any part fails (for example a duplicate licence number), nothing is saved.
5. **Doctors → Add doctor** does the same for doctors.

The plain `POST /api/users` endpoint refuses the Doctor role, so a doctor login can no longer exist without
a doctor profile. Doctor logins created before this change that have no profile are listed at the top of
**Doctors** ("Doctor profiles missing", also an admin alert); **Complete profile** fixes each one
(`GET /api/doctors/missing-profiles`, `POST /api/doctors/missing-profiles/{userId}`).

**Staff self-registration (off by default)**

The old "request a staff account" flow is still in the code but disabled. `POST /api/auth/register` returns
403 unless `hms.registration.staff-signup-enabled` is `true` (environment variable `HMS_STAFF_SIGNUP=true`).
`GET /api/public/config` reports the setting. When it is on, requests wait under **Users → Pending approvals**
for an admin to approve or reject them; when it is off, that tab is hidden unless old requests are still waiting.

**Patient sign-up (active immediately)**

1. A patient enters their personal details (name, date of birth, gender, NIC, phone, email, address),
   a username and a password.
2. This creates a patient record (`PT-…` number) linked to a login with the `PATIENT` role.
3. If the NIC or phone number already belongs to a patient record, sign-up is refused with
   "please contact reception". This stops anyone from claiming someone else's medical record.
4. The patient lands on the **patient portal** (`#/portal`). There they can:
   - book appointments (department → doctor → day strip showing open / full / leave / off days → free slot)
     and cancel their own future ones
   - follow **My lab tests**: every test with its progress (Requested → Sample collected → Completed), who
     ordered it, where and when to give the sample, and the report as PDF (view or download)
   - upload their own **documents** (PDF, PNG or JPG, at most 10 MB), download them and delete the ones they
     uploaded
   - view prescriptions
   - view invoices (with PDF receipt)
   - update their contact details and change their password

   Name, date of birth and medical details can only be changed by reception.

**Sign in with Google (patients only)**

The sign-in and registration pages of the web app show Google's button. The server (`POST /api/auth/google`) checks the
token Google issued: its signature, that it was made for this app, its expiry and that the email address is verified.

- **First visit**: the patient adds date of birth, gender and phone, and is signed in. The account has no password.
- **Email already used by a patient account**: its password is asked once to connect the two (`/api/auth/google/link`),
  because the app does not verify email addresses typed at sign-up. Wrong passwords count towards the lockout.
- **Staff** cannot use Google; they keep their username and password.

The client ID is `hms.google.client-id` in `application.yml` (or `HMS_GOOGLE_CLIENT_ID`); set it empty to hide the button.
It is public, and no client secret is used. While the Google project is in *Testing*, only the test users listed under
**Google Auth Platform → Audience** can sign in. To open the app on another address, add that address under
**Clients → Authorised JavaScript origins**.

**Access separation**

* Patients can only call `/api/portal/**`. That API always resolves the patient from the signed-in
  user and never from an id in the request. Every staff API returns 403 to a patient, and the app
  sends a patient who opens `/app/...` to `/portal`.
* Staff cannot use `/api/portal/**`. Admins cannot create `PATIENT` users from the Users screen, and
  cannot turn a staff account into a patient account or the reverse.

**Staff dashboards**

All staff share one dashboard layout: a header with greeting, date and role; KPI cards; quick actions; a main
work area; and a right rail with tasks, alerts and attendance. The content depends on the role:

| Role | Main focus | Quick actions |
|------|-----------|---------------|
| Doctor | Today's timeline with **Start consultation**, patients waiting, lab results to review (not yet reviewed), follow-ups due, recent patients, my inpatients | New consultation, Write prescription, Order lab test (from any patient record), My schedule and leave |
| Nurse | Inpatients and beds, today's appointments, samples to collect, waiting queue | Check in, Admit, Transfer/discharge, Collect sample |
| Receptionist | Today's appointments with **Check in**, new registrations, unpaid bills | Register patient, Book appointment, Take payment |
| Lab staff | Urgent-first request queue (flagged after 24 h), samples to collect, results to enter | Collect sample, Enter result, Test catalogue |
| Pharmacist | Prescriptions to dispense, stock alerts, recent stock movements | Dispense, Add stock |
| Accountant | Revenue today and this month, outstanding, collections chart, unpaid and settled invoices | Create invoice, Record payment |
| Admin | Hospital KPIs, appointment and revenue charts, staff on duty, leave requests, audit highlights, system alerts | Add user, Add doctor, Reports |

The top bar shows the page title, a global search (**Ctrl+K**: patients by name, number or phone, and every
page the role can open) and a notification bell (`GET /api/notifications`, role-specific, refreshed every
minute). The sidebar only lists pages the role may open, and the backend checks every request again.

**Workflow hand-offs (one click from one role to the next)**

* Reception books → **Check in** on the dashboard or Appointments → the patient appears in the doctor's
  "Waiting for you" → **Start consultation**. Saving the consultation completes the appointment, sends the
  prescription to the pharmacy queue and the lab tests to the lab queue, and returns the doctor to the dashboard.
  Cancel asks before discarding anything typed.
* **Lab process.** A doctor orders tests in the consultation or at any time from the patient record
  (**Order lab test**: tests, Routine/Urgent, clinical note). Each request records the ordering doctor and,
  when it comes from a consultation, the visit and appointment. Lab queue: urgent first, then oldest.
  Nurse or lab staff **Collect** (collector recorded) → lab **Enter result** (lab staff recorded) → the
  ordering doctor gets **Lab results to review** on the dashboard and bell (`/app/lab?review=1`), opens the
  result, adds an optional comment and **Mark reviewed**. A corrected result must be reviewed again. The
  patient sees each request at once in **My lab tests**, with where and when to give the sample, and the
  PDF report when it is completed (patient, ordering doctor, test, sample id, collected and reported times,
  result, unit, reference range, abnormal flag, lab staff, doctor's comment). Staff print the same report
  from the Laboratory page or the patient record.
* **Doctor leave and blocked times.** Doctors add them under **My Account → My consulting schedule →
  Leave & blocked days**; admin and reception use the beach icon on **Doctors**. A leave is a day, a date
  range, or part of each day (e.g. 13:00–15:00), with a reason. Those slots show "Doctor on leave" and the
  server refuses bookings in them (staff and portal). If booked appointments fall inside, they are listed
  first: keep them, or **Mark for rescheduling**, which puts them in a list at the top of Appointments and
  in the reception bell. Nothing is cancelled automatically.
* **Booking screens** show why each slot is unavailable (booked, time passed, doctor on leave), a day strip
  for the next two weeks, "Doctor not available on this day" for days off, and a **Next available** button.
  When no date has been picked yet they open on the doctor's next free day.
* Pharmacy **Dispense** → medicines become billable. Discharge → the stay becomes billable.
* **Billing → Ready to bill** (also on the accountant dashboard and bell) lists every patient with completed
  consultations, lab tests, dispensed medicines or discharged stays that are not on an invoice yet, with
  **Create invoice**. `GET /api/billing/unbilled-patients`.
* The **patient record** is the hub: Book appointment, Admit (pre-filled), New consultation, Create invoice,
  a Billing tab (charges not yet invoiced plus invoices) and Start on open appointments.
* Dashboard cards, quick actions and notifications open the list already filtered, for example
  `/app/appointments?status=CHECKED_IN&today=1`, `/app/lab?status=SAMPLE_COLLECTED`, `/app/billing?status=UNPAID`,
  `/app/billing?tab=ready`.
* Doctors edit their own consulting hours under **My Account → My consulting schedule** (admins under Doctors).
  The backend only allows a doctor to change their own schedule.

## 3b. Payments, approvals and donations

Patients pay **before** an online booking goes to the doctor and **before** they can see a completed lab report.
They choose one of three ways:

| Way to pay | What happens |
|---|---|
| **PayHere** (card, bank, wallet) | Confirmed automatically when PayHere tells the server. The lab report then opens by itself. |
| **Cash at reception** | The patient gets a code such as `CASH-NP8DEJP`. Reception opens **Payments**, finds the code and presses **Cash received**. |
| **Bank slip** | The patient uploads a photo or PDF of the slip. Reception opens it and presses **Approve**, or **Reject** with a reason. |

**Cash works for every payment:** appointments, lab reports, donations and unpaid hospital invoices (portal ->
**Invoices -> Pay in cash**). Each gives a code, stays *Waiting for approval*, and counts only after **Cash received**.
Codes for lab reports, invoices and donations work for 14 days. Cash for an invoice is added to that same invoice. If the
invoice is paid or cancelled in Billing first, its open code stops working, so the money cannot be taken twice.

Nothing is unlocked until the payment is confirmed or approved. Amounts are always calculated by the server, and a
paid invoice is created automatically (Billing shows the method and who approved it).

**What happens to a booking:** Waiting for payment -> Waiting for approval (cash or slip only) -> Waiting for doctor
-> Confirmed, or Not accepted.

* An unpaid PayHere booking holds its time for 15 minutes, a cash booking for 24 hours.
* Doctors answer under **Appointment requests** on their dashboard. A rejection needs a reason; the patient sees it
  and can book another time.
* If a doctor does not answer within 24 hours, reception sees the request and can move it to another time or doctor.
* Bookings made by reception are confirmed at once, unless the doctor turned on *Ask me before reception books a
  patient* under **My Account**.
* When a paid booking is rejected or cancelled, the payment goes to **Payments -> Refunds due**. The money is given
  back by hand (PayHere dashboard, cash or bank) and then recorded there by an accountant or administrator.

**Payments that PayHere did not confirm:** if a patient paid but the server never heard from PayHere (for example the
tunnel was off), the payment is under **Payments -> PayHere not confirmed**. *Ask PayHere* checks it (needs the PayHere
API key below), or an accountant confirms it by hand with the payment number from the PayHere dashboard.

**Donations:** the **Donate** button on the home page opens a public page (no account needed, from LKR 100) that uses
the same PayHere checkout, cash at reception or a bank slip. The donor gets a receipt PDF. Only administrators and accountants see
**Donations** (totals, filters, PDF and CSV). Donations are kept apart from patient revenue.

**Illness and medicines:** administrators can open **Reports -> Illness & medicines** to see which illness patients had
and which medicines they were given. Each time it is opened or exported, this is written to the audit log.

### Setup

1. **Merchant ID** is already set (`1239920`, sandbox). Change it with `HMS_PAYHERE_MERCHANT_ID` if needed.
2. **Merchant Secret:** open `backend\config\payhere.local.properties` and replace `PASTE_SANDBOX_SECRET_HERE`
   with the secret from the PayHere sandbox (Settings -> Domains & Credentials). Or set the environment
   variable `HMS_PAYHERE_SECRET` instead. This file is listed in `.gitignore`: never commit it, never paste the
   secret into the Flutter app. The secret is used only on the server and is never logged or returned.
   Restart the server afterwards. Until a secret is set, patients see "Online payments are not configured".
3. **Allowed domain:** in the PayHere sandbox, under Settings -> Domains & Credentials, add the domain the app
   runs on (`localhost` for local testing, or your tunnel's host name).
4. **Payment confirmation (notify_url):** PayHere confirms payments by calling
   `/api/payments/payhere/notify` on your server, so the server must be reachable from the internet. Locally,
   start a tunnel and set its address as `payhere.public-url` in the same properties file (or `HMS_PUBLIC_URL`):

   ```powershell
   ngrok http 8080
   ```

   or

   ```powershell
   cloudflared tunnel --url http://localhost:8080
   ```

   Without a tunnel the server never hears about the payment, unless step 5 is done.
5. **PayHere API key (recommended):** with it the server asks PayHere itself, so payments are confirmed even when the
   notification cannot arrive. In PayHere open Settings -> API Keys -> Create API Key, allow the *Automated Charging
   API*, save, then press View Credentials. Put the two values in the same properties file:

   ```properties
   payhere.app-id=...
   payhere.app-secret=...
   ```
   After a restart the server log says `PayHere: API key works`, or why it does not.
6. **Bank account for slips:** set `HMS_PAYMENTS_BANK_DETAILS` (or `bank-details` in `application.yml`) to the
   hospital's account. Until then people are told to ask reception.
7. **Test cards** (sandbox only; check PayHere's sandbox documentation for the current list): Visa
   `4916217501611292`, MasterCard `5307732125531191`, any future expiry date and any CVV.

### Switches

| Setting | Default | Meaning |
|---|---|---|
| `HMS_PAYMENTS_ENABLED` | `true` | `false` turns the pay-first rule off (bookings confirmed at once, reports open) |
| `HMS_PAYHERE_SANDBOX` | `true` | `false` uses the live PayHere checkout (needs live credentials) |
| `payhere.dev-simulate` / `HMS_PAYMENTS_DEV_SIMULATE` | `false` | Development only: shows a "Simulate sandbox payment" button that confirms a payment without PayHere. Works only in sandbox mode. Never enable it on a real server. |
| `HMS_PAYMENTS_HOLD_MINUTES` | `15` | How long an unpaid booking holds its time |
| `HMS_PAYMENTS_CASH_HOLD_HOURS` | `24` | How long a "pay at reception" booking is kept |
| `HMS_APPROVAL_HOURS` | `24` | After this, reception sees that a doctor has not answered |
| `HMS_DONATION_MIN` / `HMS_DONATION_PURPOSES` | `100` / three purposes | Smallest donation and what people can give for |

## 3c. AI assistant (Google Gemini)

Visitors open it with **Ask us** on the home page. Staff open it from the dashboard or with the star button at the top.
Until a key is set it says "AI assistant is not configured" and nothing is sent to Google.

**Turn it on**

1. Create a key at <https://aistudio.google.com/apikey>.
2. Open `backend\config\gemini.local.properties` and replace `GEMINI_API_KEY_HERE` (or set `HMS_GEMINI_API_KEY`).
3. Restart the server. The key stays on the server: it is never logged, returned by the API or put in the app.

The model is `gemini-3.8-flash`; change it with `gemini.model` in the same file or `HMS_AI_MODEL`. `HMS_AI_ENABLED=false`
turns the assistant off. Keep `hospital-info` in `application.yml` correct: it is what visitors are told.

**What each role can ask**

| Who | Examples |
|---|---|
| Visitor | departments, doctors and fees, free days, opening hours, how to book, pay and donate |
| Administrator | new patients, revenue, busiest department, appointment numbers, pending lab requests, low stock, unpaid invoices, donations |
| Doctor | own appointments and requests, own patients: history, lab results, earlier consultations |
| Nurse | inpatients, patients waiting, samples to collect, basic patient details, free times |
| Receptionist | find a patient, free times, appointments and cancellations of a day, payments to approve |
| Pharmacist | low stock, expiring batches, pending prescriptions |
| Accountant | revenue, unpaid invoices, refunds and open payments, donations |
| Laboratory | pending lab requests |

The system does not record which nurse a patient is assigned to, nursing notes or care tasks, so the assistant says so
and offers the closest list instead.

**How it stays safe**

* The model cannot reach the database. It can only ask the server for a fixed list of look-ups, which run as the
  signed-in person with the same access rules as the screens. It cannot change anything.
* At most 4 look-ups per question and 20 rows per list. Staff: 20 questions per 10 minutes, 200 a day. Visitors: 10 per
  10 minutes per address, 500 a day together.
* Each question is in the audit log (who, role, which look-ups), without the question, names or results.
* Chats are kept only in the browser's memory.

**Privacy: read this before using real patient data.** To answer a question, the question and the looked-up rows (for a
doctor that can include a patient's history) are sent to Google. Google's terms say that content sent with a **free**
key may be read by people and used to improve its products, and that no sensitive or personal information may be sent
with it. Use a key with billing turned on. The terms also do not allow use in clinical practice or for medical advice,
so check the current Gemini API terms and your data-protection obligations before turning this on in a real hospital.

## 4. Configuration

Settings are in `backend/src/main/resources/application.yml`. Each one can be overridden with an
environment variable:

| Variable | Purpose | Default |
|---|---|---|
| `HMS_DB_URL` | JDBC URL | `jdbc:mysql://localhost:3306/hms_db?createDatabaseIfNotExist=true...` |
| `HMS_DB_USERNAME` / `HMS_DB_PASSWORD` | MySQL login | `root` / `password` |
| `HMS_JWT_SECRET` | HS256 signing key (base64, 32+ bytes) | development key |
| `HMS_DATA_KEY` | AES-256 key for encrypting medical data (base64, 32 bytes) | development key |
| `HMS_ALLOWED_ORIGINS` | Extra browser origins allowed by CORS (development only) | `http://localhost:5000,...` |
| `HMS_WEB_DIR` | Folder of the Flutter release build served at `/` (falls back to the embedded copy) | `../frontend/build/web` |
| `HMS_OPEN_BROWSER` | Open http://localhost:8080 when the server is ready (the IntelliJ run configuration sets it) | `false` |
| `HMS_DEMO_DATA` | Load demo data into an empty database | `true` |
| `HMS_UPLOAD_DIR` | Folder for encrypted patient documents | `./uploads` |
| `HMS_ANDROID_APK` | Android app sent by **Download Android app** on the home page | `../../HMS_Mobile_App/MediCare-HMS.apk` |
| `HMS_LAB_LOCATION` / `HMS_LAB_HOURS` / `HMS_LAB_INSTRUCTIONS` | Sample collection place, hours and instructions shown to patients | Ground floor, Block B; Mon–Sat 7–18, Sun 8–12 |

The keys in `application.yml` are for development only. Before going live, generate new ones (for
example `openssl rand -base64 32`), set them as environment variables, and back up `HMS_DATA_KEY`
safely. Encrypted records cannot be read without it.

The release app calls the API on its own address (`/api`). To point it somewhere else, build with
`--dart-define=API_BASE_URL=http://server:8080/api`.

## 5. Security implemented

* Passwords hashed with BCrypt (cost 12), with a password policy (8+ characters, upper, lower, digit, symbol).
* JWT access tokens (15 min), plus rotating refresh tokens stored only as SHA-256 hashes
  (12 h absolute, 30 min idle). The app signs users out after 15 min of inactivity.
* After 5 failed logins, the account locks for 15 minutes. Login errors do not reveal whether a username exists.
* Role-based access on every endpoint (`@PreAuthorize`) and in the UI. Doctors see only their own patients' work.
* AES-256-GCM encryption at rest for allergies, chronic conditions, diagnoses, clinical notes, lab results,
  admission notes, uploaded patient documents and bank slips.
* Audit log of logins, logouts, lockouts and every create, update and delete (who, what, when, IP), plus views of the
  illness report, donation exports and AI questions.
  Request bodies, passwords and tokens are never logged or returned.
* Validation on every request DTO, with consistent JSON errors. Entities are never exposed.

## 6. Modules

Patients (registration, search, history, documents, including patient uploads from the portal) ·
Appointments (doctor schedules, doctor leave and blocked times, slot booking with reasons, clash prevention,
calendar, reschedule/cancel, check-in) · Consultation and medical records
(vitals, diagnosis, prescriptions, lab orders) · Inpatients (admit, transfer, discharge) ·
Laboratory (catalogue, ordering from the record, queue, sample, results, doctor review, PDF report) · Pharmacy (inventory, batches,
FEFO dispensing, low-stock and expiry alerts, stock movements) · Billing (invoice from unbilled
services, discount/tax, payments, printable receipt) · Doctors and departments · Staff
(employees, attendance, leave) · Reports (patients, appointments, revenue, pharmacy, laboratory,
staff, with PDF export) · Users and roles · Audit log · My account.

Landing page design and photography are based on the free Docmed template by Colorlib (credited in the site footer, as its licence requires). Doctor portraits are placeholders: replace them with real photos before going live.

Patient self-service portal: added in v1.1, see section 3a. Payments, approvals and donations: see section 3b. AI assistant: see section 3c.
Still not included (listed under "Future Enhancements" in the spec): SMS/email notifications.

**Android app:** the app is in `mobile_app` in this repository (`D:\HMS_Mobile_App` on the development PC). **Download Android app** on the home page sends its
`MediCare-HMS.apk`. The server reads that file at each download, so after a new
`flutter build apk --release` only copy the result over `MediCare-HMS.apk`. Another place: set `HMS_ANDROID_APK`.
The button is hidden while the file is missing. To download on a phone, open this website on the phone with the PC's
network address (`http://<PC's IPv4 address>:8080`, same Wi-Fi) and enter the same address in the app under
**Change server address**.

**Android app on a hosted website** (anyone can download it, and it connects by itself):

1. Give the website an `https://` address. The app refuses plain `http` over the internet.
2. Build the app with that address: `D:\HMS_Mobile_App\tool\build-apk.bat https://your-address`.
3. Copy the new `MediCare-HMS.apk` to the hosting server and set `HMS_ANDROID_APK` to its full path there.

## 7. Backups

`scripts\backup-db.bat` writes a timestamped dump to `backups\`. To run it daily, schedule it in
Windows Task Scheduler and set `MYSQL_PWD` for that task. Also back up `backend\uploads\`, which
holds the encrypted patient documents.

## 8. Tests

* `python scripts/e2e_test.py`: 49-step API check against a running backend. It covers login for all
  roles, RBAC denials, booking, double-booking rejection, consultation with prescription and lab order,
  lab result, dispensing, admission and discharge, invoice and payment, attendance, leave, reports and audit.
* `cd frontend && flutter test` runs the validator, error-message, payment, export and assistant tests.
* `ManualPaymentTest` and `DoctorDecisionTest` cover cash, slips, refunds, PayHere re-checks, accept, reject and moving a
  request. `AiAssistantTest` covers the assistant with a scripted model: tools per role, refusals, limits and the audit log.
* `backend\src\test\java\com\hms\payment\OnlinePaymentTest.java` checks the PayHere hashes (against
  independently computed values), notification signatures, amount/currency checks, duplicates, hold expiry,
  locked lab reports and patient-to-patient access.
* `cd backend && .\mvnw.cmd test` runs the backend unit tests: slot generation (free, booked, passed, on leave,
  day off), refusal of bookings inside a leave, and the file-type check for uploads. The first run needs
  internet access to download the Maven test runner.
* Patient uploads: PDF, PNG or JPG only, at most 10 MB, checked by the file's leading bytes (a renamed file is
  refused), file name stripped of any path, encrypted at rest, 20 uploads per hour per patient. A patient can
  only list, download and delete their own uploads; staff see them in the patient's Documents tab marked
  "Uploaded by patient".
* The UI is responsive from 360 px phones to 2560 px screens:
  - below 1000 px the sidebar becomes a drawer
  - below 600 px tables become cards and forms open full screen

  Animations follow the operating system's "reduce motion" setting.

## 9. Put it online (Render + TiDB Cloud)

`Dockerfile` builds the website and the server into one image, and `render.yaml` tells Render how to run it. The
database is TiDB Cloud Starter, which is MySQL-compatible.

In Render choose **New > Blueprint**, pick this repository and fill in:

| Setting | Value |
|---|---|
| `HMS_DB_HOST` | the host from TiDB Cloud (Connect) |
| `HMS_DB_USERNAME` | the user name from TiDB Cloud, with its prefix |
| `HMS_DB_PASSWORD` | the password generated in TiDB Cloud |
| `HMS_DEMO_PASSWORD` | a new password for all the demo accounts, at least 8 characters |

Render creates the login key and the data key itself. Never change `HMS_DATA_KEY` afterwards: encrypted patient data
could no longer be read.

On Render's free plan the site sleeps after 15 minutes without visitors, and **uploaded files (slips, documents) are
lost** whenever it sleeps or restarts. Real use needs a paid instance with a disk, and `HMS_UPLOAD_DIR` pointing to it.
Google sign-in needs the new address under Authorised JavaScript origins. The PayHere (`HMS_PAYHERE_SECRET`) and Gemini
(`HMS_GEMINI_API_KEY`) keys are added under Environment in Render.

**Railway** (railway.com) works too, and its free plan needs no card: New Project > GitHub repository, add the settings
above plus `SPRING_PROFILES_ACTIVE=cloud`, `HMS_JWT_SECRET` and `HMS_DATA_KEY` (each 32 random bytes in Base64) under
Variables, then Settings > Networking > Generate Domain, and redeploy so the server learns its address.
