# Put Shine Twice on your iPhone without a Mac

GitHub builds the app on Apple computers in the cloud and sends it to **TestFlight**, Apple's app for installing test versions. You do everything below in a web browser, plus the TestFlight app on your iPhone.

There are two cloud jobs, both in `.github/workflows/ios.yml`:

| Job | What it does | Needs |
|---|---|---|
| **build** | Checks that the app compiles. Runs on every change. | Nothing |
| **testflight** | Builds a signed version and uploads it to TestFlight. | The Apple steps below |

## 1. Join the Apple Developer Program ($99 a year)

1. Go to <https://developer.apple.com/programs/enroll/> and sign in with your Apple ID.
2. Enroll as an **Individual**. Apple can take up to 48 hours to approve you.
3. Once you're approved, open <https://developer.apple.com/account> and go to **Membership details**. Copy your **Team ID**, a 10-character code such as `A1B2C3D4E5`.

## 2. Create the app in App Store Connect

1. Go to <https://appstoreconnect.apple.com> → **Apps** → **+** → **New App**.
2. Fill in the form:
   - **Platform:** iOS
   - **Name:** Shine Twice. If that name is taken, try "Shine Twice: 3D Photos".
   - **Primary language:** English
   - **Bundle ID:** choose **Register a new bundle ID** (this opens the developer site). Enter a unique ID in reverse-domain style, such as `com.yourname.shinetwice`, then come back and select it.
   - **SKU:** `shinetwice`
3. Press **Create**.

## 3. Create an App Store Connect API key

This key lets the cloud build sign and upload the app for you.

1. In App Store Connect, open **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys**. If this is your first key, press **Request Access** first.
2. Press **+**, name the key `GitHub`, and set **Access** to **Admin**. Admin access is needed so the build can create signing certificates.
3. Press **Generate**, then copy:
   - the **Key ID**, shown in the key's row
   - the **Issuer ID**, shown above the table
4. Press **Download** to get the `.p8` file. **Apple lets you download it only once**, so keep it somewhere safe.

## 4. Add the secrets to GitHub

In the GitHub repository, open **Settings** → **Secrets and variables** → **Actions**.

On the **Secrets** tab, press **New repository secret** four times:

| Name | Value |
|---|---|
| `ASC_KEY_ID` | Key ID from step 3 |
| `ASC_ISSUER_ID` | Issuer ID from step 3 |
| `ASC_KEY_P8` | The whole `.p8` file, including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----` lines. Open it in Notepad or TextEdit to copy it. |
| `APPLE_TEAM_ID` | Team ID from step 1 |

On the **Variables** tab, press **New repository variable**:

| Name | Value |
|---|---|
| `BUNDLE_ID` | The bundle ID from step 2, such as `com.yourname.shinetwice` |

Never paste these values into a chat. Enter them only on this GitHub page.

## 5. Run the build

1. In the repository, open **Actions** → **iOS build** → **Run workflow** → **Run workflow**.
2. The run takes about 15 to 25 minutes. A green check means the build was uploaded.
3. Apple then processes the build, which usually takes 5 to 30 minutes. You'll get an email when it's ready.

From now on, every change pushed to `main` uploads a new build automatically.

## 6. Install the app on your iPhone

1. In App Store Connect, open your app → **TestFlight** → **Internal Testing** → **+**. Create a group, then add yourself as a tester.
2. Install **TestFlight** from the App Store on your iPhone.
3. Open the invite email on your iPhone, or open TestFlight directly, then tap **Install**.

TestFlight builds expire after 90 days. Any new push uploads a fresh build.

## If something fails

Open the failed run in **Actions** and look for the red step. You can paste the error lines into the project chat (never the secrets), and Claude can fix the problem.
