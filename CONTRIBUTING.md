# Contributing to Muraja'ah

Thanks for your interest in improving **Muraja'ah**! Contributions, bug reports, and small focused improvements are welcome.

## Getting Started

1. **Fork and clone** the repository:
   ```bash
   git clone https://github.com/YOUR-USERNAME/Muraja-ah.git
   cd Muraja-ah
   ```
2. **Create a branch** for your change:
   ```bash
   git checkout -b fix/short-description
   ```
3. **Install dependencies:**
   ```bash
   flutter pub get
   ```
4. **Run the app:**
   ```bash
   flutter run
   ```

## Before Opening a Pull Request

Run static analysis and tests from the project root:

```bash
flutter analyze
flutter test
```

If you changed Android native code (`android/`), also confirm a debug or release build succeeds:

```bash
flutter build apk --debug
```

## Guidelines

- **Keep changes scoped:** One bug fix or feature per PR; avoid unrelated refactors or reformatting untouched files.
- **No secrets or binaries:** Never commit APKs, AABs, keystores (`*.jks`, `*.keystore`), `key.properties`, or `android/local.properties`.
- **Keep it offline-first:** Do not add network calls, analytics, or login flows unless explicitly requested.
- **Respect schema migrations:** If you change SQLite tables in `lib/services/database_service.dart`, bump the database `version`, add an `onUpgrade` migration, and cover it with a test.
- **Update tests:** Add or adjust tests in `test/` when changing behavior.

## Reporting Issues

Use the GitHub issue templates for bug reports and feature requests, and include your Flutter version, Android version, and clear steps to reproduce.
