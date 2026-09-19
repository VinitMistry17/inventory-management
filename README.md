# TagVault — Personal Inventory Management App

A cross-platform mobile app to track personal belongings — warranties, insurance, documents, and valuables — with QR code tagging, expiry reminders, and cloud-backed photo/document storage.

Built as a portfolio project to demonstrate practical Flutter development skills: clean architecture, state management with Riverpod, and full REST API integration with a custom Laravel backend.

## Features

- 🔐 **Authentication** — Register/Login with Laravel Sanctum token-based auth
- 🏠 **Dashboard** — At-a-glance overview of total items, urgent alerts, and recently added items
- 📦 **Item Management (CRUD)** — Add, view, edit, and delete inventory items
- 🗂️ **Smart Categories** — Predefined + custom user-created categories, with category-aware form logic (e.g. Insurance items always show a renewal date, no toggle needed)
- 📅 **Expiry & Warranty Tracking** — Color-coded status (ok / warning / expired) computed from item expiry dates
- 🔔 **Alerts Screen** — Sorted list of items needing attention soon
- 🔍 **Search & Filter** — Debounced search with category filtering
- 📷 **QR Code Scanning & Generation** — Scan a physical item's QR tag to jump straight to its details; QR codes generated on-device
- ☁️ **Cloud Media Storage** — Photos (up to 5) and PDF documents uploaded via Cloudinary
- 👤 **Profile & Settings** — Notification preferences, reminder timing, logout

## Tech Stack

**Frontend**
- Flutter
- Riverpod (state management — manual providers, no code generation)
- Clean Architecture (data / domain / presentation layers)
- `http` for REST API calls
- `flutter_secure_storage` + `shared_preferences` for local storage
- `mobile_scanner` for QR scanning
- `qr_flutter` for on-device QR generation
- `image_picker` / `file_picker` for media selection
- `url_launcher` for opening documents

**Backend**
- Laravel (REST API)
- SQLite
- Laravel Sanctum (token authentication)
- Cloudinary (media storage)

## Architecture

The app follows a simplified clean architecture, split into three layers per feature:

lib/features/<feature>/
data/
models/ → JSON serialization (request/response models)
datasources/ → Raw API calls (http package)
repositories/ → Repository implementation
domain/
repositories/ → Abstract repository contracts
usecases/ → Single-responsibility business logic units
presentation/
providers/ → Riverpod providers (wiring + state controllers)
screens/
widgets/


Each layer only depends on the layer below it, making the codebase easier to test, extend, and reason about — for example, swapping the data source (API → local DB) wouldn't require touching the UI or business logic.

## Screens

| Screen | Description |
|---|---|
| Auth | Register / Login |
| Home | Dashboard — stats, alerts, categories, recent items |
| Items | Full inventory list with search & filter |
| Add/Edit Item | Create or update an item, with photo/document upload |
| Item Detail | View item info, QR code, open document, edit/delete |
| Scan | QR scanner → jumps to item detail |
| Alerts | Items expiring soon or already expired |
| Profile | Account info & settings |
