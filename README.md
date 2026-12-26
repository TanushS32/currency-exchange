# Currency Exchange

Credit-note calculator for currency exchange: enter currency lines (qty × rate), and it works out GST on the CN value, service charges with GST, and the total payable for a sale or purchase. Quotes are saved to a history and can be shared as a picture.

**Live web app:** https://tanushs32.github.io/currency-exchange/

## Using it
- **Quote tab:** add currency lines, set service charges or switch on *No charges*, then **Save** or **Preview & Share**.
- **Edit the total directly:** type the amount you want in *Total Payable*; the app works out the qty for the selected line (the ● on the left when there are several lines).
- **History tab:** search by currency, amount, quote number or sale/purchase; *Reuse* loads a quote back.
- On the web, history is kept in this browser on this device. Clearing the browser's site data clears it.

## Charges (same rules as the desktop app)
| CN value | GST on CN |
|---|---|
| up to ₹25,000 | ₹45 |
| ₹25,000 – ₹1,00,000 | ₹45 + 0.18% of the part above ₹25,000 |
| above ₹1,00,000 | ₹180 + 0.09% of the part above ₹1,00,000 |

Service charges carry 18% GST. GST and charges together are rounded to the nearest rupee (.5 rounds up). The CN value can't be more than ₹10,00,000.

## Web app on iPhone
The live site is the plain HTML/JavaScript app in `pwa/` (no build step). Open the link in Safari, tap **Share → Add to Home Screen**. It works offline, keeps an unsaved quote if iOS closes it, and **History → Back up** saves all quotes to a file (Restore brings them back, e.g. on a new phone).

It replaced the Flutter web build, which on iPhone needed two taps to open the keyboard, dropped the keyboard between boxes and froze after being in the background. Quotes saved by the old web build are picked up automatically (same storage).

## Development
```
flutter pub get
flutter test
flutter run -d chrome
```
Every push to `main` is checked (`flutter analyze`, `flutter test`) and then `pwa/` is published to GitHub Pages by `.github/workflows/deploy-web.yml`. To try the web app locally: `python -m http.server -d pwa` and open http://localhost:8000. The iOS build (unsigned, for AltStore) is made on Codemagic from `codemagic.yaml`.
