# DhanPath Privacy Policy

**Last updated: November 29, 2026**

DhanPath is an offline-first personal finance app. The app does not operate a
cloud account or backend for financial records.

## Information processed on your device

DhanPath stores transactions, categories, budgets, and preferences in app-local
storage. You may enter records manually, import a statement, or allow Android
SMS and notification access so the app can look for financial activity. SMS,
notification, statement, and transaction data is parsed on your device and is
not uploaded to a DhanPath server.

OTPs and messages from personal phone numbers are never stored. A message the
parsers cannot read is kept for your review only if it comes from a bank or
service and mentions an amount; at most 500 such messages are kept. With
notification access, only notifications from a fixed list of known payment
and bank apps are parsed; every other app, including chat, SMS and email
apps, is ignored. Message and notification content is never written to the
device log.

Voice recognition (voice entry and Awaaz) runs in on-device mode by default.
If the phone has no offline speech pack for the chosen language (often the
case for Gujarati or Hindi), DhanPath asks before switching to the phone's
online recognition. If you agree, the phone's speech service (usually Google)
receives that audio to turn it into text, under that provider's privacy
policy. You can decline and type instead. Spoken replies use the phone's
on-device text-to-speech. DhanPath never sends voice recordings or
transcripts to its own servers, and has none.
The optional notification shortcut does not listen for a wake word. Microphone
access is requested only after you open voice entry.

Purchases of DhanPath Pro go through Google Play Billing. Google's billing
library may send its own diagnostic data about the purchase flow to Google;
it never receives your transactions, budgets or messages.

## Permissions

SMS and notification access are optional Android features used to find
transaction information. Microphone access is requested only for voice entry.
You can deny these permissions and add transactions manually. Biometric checks
are performed by the operating system; DhanPath does not receive biometric
data.

## Backups, exports, and deletion

Android cloud backup is disabled for DhanPath. On iOS, the app excludes its
local storage folders from device backup. You can create a backup or export
from the app and choose where to save or share it. The selected destination may
store or transmit that file under its own terms; DhanPath does not receive a
copy. New `.dhanpath` database backups are encrypted on-device with a password
you choose. DhanPath does not store or recover that password. Older `.db`
backups can still be restored after confirmation, but those files are not
encrypted. CSV and PDF exports are readable files. The copy DhanPath creates
for sharing, and copies of statements or backups you import, are deleted from
the app's storage the next time the app starts (shared files after 30 minutes).

Settings > Erase All DhanPath Data permanently deletes every transaction,
account, budget, rule, saved message, your PIN and all settings from the
device. Clear All Transactions removes only transaction history.

The optional app lock controls access to the app but does not encrypt the
SQLite database. While app lock is on, DhanPath is hidden in the recent apps
screen and screenshots are blocked, and repeated wrong PINs lock entry for
increasing periods up to one hour. Notifications are marked private: if your
phone is set to hide sensitive notification content, amounts and payees are
hidden on the lock screen. Protect your device with its operating system security.

## In-app purchases and other services

Google Play or Apple processes DhanPath Pro purchases and restorations. The
store handles payment information and provides DhanPath with purchase status.
DhanPath stores the Pro entitlement locally and does not send purchase details
to a DhanPath server. Store use is subject to the relevant store's privacy
terms.

DhanPath has no account service, analytics, or advertising SDK. The only
built-in component that connects to the internet is Google Play Billing, used
for Pro purchases; it reports purchase activity to Google. Opening an
external link or selecting an export destination connects to the service you
choose.

## Contact

For privacy questions, contact the developer using the support contact shown
on the DhanPath app store listing.
