# WFM landing site

Standalone Flutter web site served at the site root; the app itself lives under
`/app/`. The site has a shared header and separate pages for the product
overview, server creation, client setup, deployment guidance and downloads.

## Develop

```sh
flutter pub get
flutter run -d chrome
```

## Test

```sh
flutter test                    # widget + golden tests
flutter test --update-goldens   # regenerate test/goldens/*.png
```

## Layout

- `lib/app.dart` - app shell, theme, locale and named routes
- `lib/shell.dart` - shared header, footer and content building blocks
- `lib/pages/` - home, info, server, clients, deployment and downloads pages
- `lib/lightbox.dart` - screenshot lightbox viewer
- `lib/screenshot.dart` - theme and locale aware screenshot loading
- `lib/showcase.dart` - hand-drawn feature mockups
- `lib/releases.dart` - GitLab releases fetcher (injected in tests)
- `lib/l10n/` - own ARB set (en, en_GB, zh, ru, ga), separate from the app
- `assets/screenshots/` - app golden PNGs, refreshed from `../test/goldens/`
  by CI on deploy
- `web/` - index.html, manifest and icons

All user-facing strings go through the ARB files; the release fetcher is
injected so tests never hit the network.
