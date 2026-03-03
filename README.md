# Highlights

A native iOS app to collect, organize, and review highlights from Kindle, web articles, Readwise, and manual entries. Built with SwiftUI, SwiftData, and Supabase.

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

## Features

- **Highlight Management** — Store highlights with source, title, author, tags, and notes
- **Kindle Import** — Parse `My Clippings.txt` directly from your Kindle
- **Readwise Import** — Import your Readwise library via CSV export
- **Web Capture** — Share extension to save highlighted text from Safari
- **Manual Entry** — Add quotes and passages manually
- **Spaced Repetition** — SM-2 based review scheduling with swipe gestures
- **Supabase Sync** — Bidirectional sync with Supabase PostgreSQL
- **Daily Review** — Push notifications to surface highlights for review
- **Search & Filter** — Full-text search, filter by source type, favorites, mastered

## Getting Started

### Prerequisites

- iOS 17.0+
- Xcode 15.0+
- A [Supabase](https://supabase.com) project (free tier works)
- Apple Developer Account (for App Groups)

### 1. Clone the repo

```bash
git clone https://github.com/dipanshugupta/HighlightApp.git
cd HighlightApp
```

### 2. Set up Supabase

1. Create a new project at [supabase.com](https://supabase.com)
2. Go to the SQL Editor and run the contents of `supabase_schema.sql` to create the `highlights` table
3. Copy your **Project URL** and **anon/public key** from Settings → API

### 3. Configure credentials

```bash
cp Config.xcconfig.example Config.xcconfig
```

Edit `Config.xcconfig` and fill in your Supabase credentials:

```
SUPABASE_URL = https://your-project-id.supabase.co
SUPABASE_ANON_KEY = your-anon-key-here
```

> `Config.xcconfig` is gitignored — your keys stay local.

### 4. Open in Xcode

```bash
open HighlightApp.xcodeproj
```

1. Select the **HighlightApp** target → Signing & Capabilities → choose your Development Team
2. Repeat for the **ShareExtension** target

### 5. Configure App Groups

Both the app and share extension need to share data:

1. Select the **HighlightApp** target → Signing & Capabilities
2. Click **+ Capability** → **App Groups**
3. Add group: `group.com.highlights.shared`
4. Repeat for the **ShareExtension** target

### 6. Build & Run

Select your device or simulator and press `Cmd+R`.

## Architecture

**SwiftUI + SwiftData** with an actor-based service layer and Supabase sync.

```
User Input → SwiftUI Views → SwiftData → SyncManager → SupabaseService → Supabase PostgreSQL
```

| Layer | Location | Description |
|-------|----------|-------------|
| Models | `HighlightApp/Models/` | SwiftData `@Model` classes (`Highlight`, `ReviewStats`, `FavoriteSource`) |
| Views | `HighlightApp/Views/` | SwiftUI views using `@Query` and `@Published` |
| Services | `HighlightApp/Services/` | Singletons: `SyncManager`, `SupabaseService` (actor), `SpacedRepetition`, `NotificationService` |
| App | `HighlightApp/App/` | Entry point, `ModelContainer` config, `Theme.swift` design system |

### Key Patterns

- **Dual model types**: Local `Highlight` (SwiftData) ↔ `SupabaseHighlight` (Codable wire type)
- **Sync strategy**: Push all local as upserts → pull incremental changes since last sync → merge by ID with soft-delete
- **Concurrency**: `SupabaseService` is an `actor`; `SyncManager` is `@MainActor`

## Supabase Setup

The schema is defined in `supabase_schema.sql`. Key details:

- Table: `highlights` with snake_case columns
- Soft delete via `deleted_at` timestamp
- Auto-updated `updated_at` trigger
- Row-level security (RLS) — configure policies as needed

## Import Sources

| Source | How |
|--------|-----|
| **Kindle** | Connect Kindle via USB → import `My Clippings.txt` from the Import tab |
| **Readwise** | Export CSV from Readwise → import from the Import tab |
| **Safari** | Select text → Share → Save Highlight |
| **Manual** | Add tab → type or paste a quote |

## Contributing

Contributions are welcome! Please open an issue first to discuss what you'd like to change.

1. Fork the repo
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes
4. Push to the branch
5. Open a Pull Request

## License

[MIT](LICENSE)
