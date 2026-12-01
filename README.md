<div align="center">
  <img src="assets/app_icon.png" alt="FlashEXPress App Icon" width="96" />
  <h1>FlashEXPress — Gemini Integrated Flashcard App</h1>
  <p>A Flutter flashcard study application powered by the Google Gemini API (<code>gemini-2.5-flash</code>) for AI deck generation, Thai-language concept explanations, and replyable iOS notification quizzes.</p>
</div>

---

## Overview

**FlashEXPress** helps learners build, study, and review flashcards with AI assistance. Decks and notification recap history are stored locally on-device, while AI flashcard generation and answer grading send prompts, uploaded study files, and user replies to the Google Gemini API.

> **Language focus:** The app interface is in English, with support for Thai educational levels, Thai input validation hints, and Thai-language AI explanations and grading feedback.


### Gemini API change on December 1, 2026

FlashEXPress currently requests `gemini-2.5-flash`. Starting December 1, 2026, Google will automatically route those requests to `gemini-3.5-flash-lite` at the replacement model’s rates, even if the app code stays unchanged. See [Google’s deprecation notice](https://aistudio.google.com/docs/deprecations#gemini-2.5-flash-models) and [migration guide](https://aistudio.google.com/docs/whats-new-gemini-3.6#migrate-to-gemini-3-5-flash-lite).

If AI grading is unavailable, the notification reply is left ungraded and does not change study statistics.

---

## Features

- **AI Flashcard Generation (`gemini-2.5-flash`):**
  - Generate flashcards in three modes: **Prompt only**, **File only**, and **Prompt + File** (uses the file as the knowledge boundary and the prompt to focus on specific topics).
  - Supports `.pdf`, `.txt`, `.docx`, `.pptx`, and `.md` source files.
  - Customize the target card count (defaults to `20`) and **educational level** (e.g., `ป.6`, `ม.4`, `ป.ตรี`) to tune question and answer complexity.
- **Custom Decks & Built-in Sample Set:**
  - Create blank decks, add question/answer cards manually, and toggle answer visibility when browsing a deck.
  - Ships with a built-in **Sample 20 Q Set** loaded automatically on first launch.
- **Timed Study Mode & AI Explanations:**
  - Tracks response time per card during study sessions.
  - Tapping **I was wrong** sends the card to Gemini for a Thai-language explanation sheet containing a verdict (`ถูกต้อง` / `ผิด`), 2–5 sentences of conceptual reasoning, and a concise model answer.
  - Ends each session with a **Session Summary** displaying overall accuracy percentage, average response time, and per-card speed tags (`fast` ≤ 1s, `normal` ≤ 4s, `slow` > 4s).
- **Replyable iOS Notifications & Recap History:**
  - Reply to quiz questions directly from iOS notification banners or the lock screen (supported in both foreground and background states).
  - Prioritizes cards you recently got wrong (with a 10-minute per-card cooldown before repeating).
  - Grades typed answers semantically via Gemini and saves up to the last 20 responses in the **Notification recap** feed and full **Recap History** screen (with manual sync and clear actions).
- **Local Persistence:**
  - Flashcard sets are persisted locally in `flash_sets.json` via `path_provider`.
  - Notification quiz history is persisted via `shared_preferences`.

---

## Platform Support

Although Flutter's default platform directories are present in the repository, functionality currently differs by target:

| Platform | Status | Notes |
| --- | --- | --- |
| **iOS** | **Primary target** | Full support for replyable notifications (`DarwinInitializationSettings` + `AppDelegate.swift` background callback). |
| **Android** | **Partial** | Core UI works, but Android notification initialization and manifest permissions (`INTERNET`, `POST_NOTIFICATIONS`) are not yet configured. |
| **Web** | **Not supported** | Uses `dart:io` (`File`) and `getApplicationDocumentsDirectory()`, which are unavailable on Flutter Web. |
| **Desktop (macOS/Windows/Linux)** | **Untested** | Uses `dart:io`; notification reply actions are currently configured for iOS (`Darwin`) only. |

---

## Prerequisites & Installation

1. **Prerequisites:**
   - [Flutter](https://docs.flutter.dev/get-started/install) with **Dart SDK `^3.7.2`**
   - For iOS: macOS, Xcode, and CocoaPods
   - A Gemini API key from [Google AI Studio](https://aistudio.google.com/apikey)

2. **Clone the repository:**
   ```sh
   git clone https://github.com/MonGZAZA/gemini-integrated-flashcard-app.git
   cd gemini-integrated-flashcard-app
   ```

3. **Install dependencies:**
   ```sh
   flutter pub get
   ```
   If building for iOS and pods are out of sync:
   ```sh
   cd ios && pod install && cd ..
   ```

4. **Run a personal development build with your Gemini key:**
   ```sh
   flutter run --dart-define=GEMINI_API_KEY=YOUR_KEY
   ```
   This embeds the key in the application. For a distributed build, keep shared credentials on a backend.

---

## Usage Guide

- **Create a Manual Deck:** Tap **New set** → **New empty set**, enter a title, then open the deck and tap **+** to add cards.
- **Generate an AI Deck:** Tap **New set** → **New AI set (Gemini)**, set the educational level and card count, choose **Prompt only**, **File only**, or **Prompt + File**, and tap **Generate flashcards**.
- **Study a Deck:** Open any set and tap **Study**. Read the question, tap **Submit (show answer)**, and mark **I was right** or **I was wrong** (which opens an AI explanation sheet).
- **Test Replyable Notifications (iOS):** Tap the **bug icon** in the top-right AppBar on the Home screen. A replyable notification will appear after **5 seconds**—expand or long-press it to type your answer, then view the AI-graded feedback in the **Notification recap** card on the Home screen.

---

## Tech Stack & Project Structure

- **Framework:** Flutter (Material 3)
- **AI Integration:** Google Gemini REST API (`gemini-2.5-flash` via `http`)
- **Notifications:** `flutter_local_notifications`
- **Files & Storage:** `file_picker`, `mime`, `path_provider`, `shared_preferences`

```text
lib/
├── engine/
│   └── spaced_engine.dart          # T0–T9 spaced-repetition engine (WIP integration)
├── models/
│   ├── answer_evaluation.dart      # AI grading response model
│   ├── attempt_record.dart         # Per-stage attempt log model
│   ├── card_progress.dart          # Spaced-repetition progress model
│   ├── flashcard.dart              # Flashcard Q&A model
│   └── flashcard_set.dart          # Deck model + Sample 20 Q Set
├── screens/
│   ├── home_page.dart              # Deck list, Notification recap, debug trigger
│   ├── new_ai_flashcard_page.dart  # AI set builder (prompt/file/level)
│   ├── recap_history_screen.dart   # Full notification Q&A history
│   ├── set_detail_page.dart        # Card browser & manual card creation
│   ├── study_page.dart             # Timed flashcard study + AI explanation sheet
│   └── summary_page.dart           # Session accuracy, avg time & speed tags
├── services/
│   └── gemini_flashcard_service.dart # Gemini flashcard generation & grading API calls
├── storage/
│   └── flashcard_storage.dart      # Local JSON persistence (flash_sets.json)
├── main.dart                       # App entry point & initialization
└── notification_service.dart       # iOS replyable notifications & recap history
```

---

## Known Limitations & Roadmap

- **Spaced-repetition integration:** A custom spaced-repetition engine (`lib/engine/spaced_engine.dart` with T0–T9 intervals, `T_n.5` half-stages, and response-speed paths) is implemented in the codebase, but is not yet wired into `StudyPage` or automated notification scheduling.
- **Manual notification trigger:** Replyable notifications are currently triggered on demand via the Home screen debug button rather than an automated background schedule.
- **Deck & card management:** Users can create sets and add cards, but editing or deleting existing cards and sets is not yet implemented in the UI.
- **Upcoming improvements:**
  - Connect `SpacedEngine` to study sessions and scheduled notifications.
  - Add edit/delete support for cards and decks.
  - Add Android notification setup and permissions.

---

## Contributing

Contributions, issues, and feature requests are welcome. Feel free to open an issue or submit a pull request on GitHub.

## License

No license file is currently specified in this repository. Contact the repository owner for usage or licensing details.

## Support

For questions or feedback, reach out via the [MonGZAZA GitHub profile](https://github.com/MonGZAZA).
