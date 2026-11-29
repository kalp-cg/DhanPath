# Awaaz web (DhanPath's voice layer in the browser)

Awaaz lets people speak their spending in Hindi, Gujarati or English and hear their budget back. It is built into the DhanPath Android app (`lib/services/awaaz/`, `lib/screens/awaaz_screen.dart`); this folder is the same logic for any browser, so anyone can try it without an Android phone.

- **Run:** from the repository root, `docker compose up`, then open http://localhost:8080 in Chrome or Edge.
- **Live:** https://kalp-cg.github.io/dhanpath-awaaz/
- **Demo video:** https://youtube.com/shorts/DMbmN2cU_HQ
- **Tests:** `cd awaaz-web && npm test` (Node, no dependencies), or open `/tests.html`.
- **Pitch deck:** [docs/pitch-deck.pdf](docs/pitch-deck.pdf) · demo script: [docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md)

```
public/js/awaaz.js   numbers, intents, replies, conversation (pure, tested)
public/js/app.js     browser speech in/out, storage
tests/               node --test
```
