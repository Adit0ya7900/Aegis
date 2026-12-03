# Aegis — Remote-Area NGO & Community Emergency Aid Network

**Aegis** is a full-stack community emergency and humanitarian aid platform built for remote areas. When someone needs urgent medical help, clean water, food, shelter, or rescue, Aegis locks their mobile GPS, notifies nearby people within a **5 km radius**, lets them attach **audio or video help messages**, delivers immediate **simple-text RAG safety guidance** while they wait alone, connects people coming to help in a **real-time text chatbox**, and saves permanent **completion records** once help is delivered.

---

## Table of Contents

1. [High-Level System Architecture](#1-high-level-system-architecture)
2. [How We Built Aegis (Step-by-Step Journey)](#2-how-we-built-aegis-step-by-step-journey)
3. [Technology Stack — What We Used, Why, & How It Works](#3-technology-stack--what-we-used-why--how-it-works)
4. [PostgreSQL Database Design](#4-postgresql-database-design)
5. [Core Feature Workflows in Detail](#5-core-feature-workflows-in-detail)
6. [Complete API & WebSocket Reference](#6-complete-api--websocket-reference)
7. [Project Directory Structure](#7-project-directory-structure)
8. [Setup, Configuration & Running Locally](#8-setup-configuration--running-locally)

---

## 1. High-Level System Architecture

```mermaid
flowchart TB
    subgraph Client["Flutter Multi-Platform Client (Android · iOS · Web · macOS)"]
        UI["Calm Green UI Screens\n(Auth · 5 km Radar · SOS Beacon · Chat · Alerts · Profile)"]
        Loc["LocationService\n(geolocator + manual override)"]
        Media["Media Capture & Playback\n(record · image_picker · audioplayers · video_player)"]
        Net["ApiService (REST + Multipart)\nSocketService (Socket.IO Client)"]
        UI --> Loc
        UI --> Media
        UI --> Net
    end

    subgraph Server["Node.js Backend (Port 4000)"]
        Express["Express 4 HTTP Server\n(/api/auth · /api/requests · /api/chat · /api/notifications)"]
        Static["Static Asset Server\n(/ → Flutter build/web · /uploads → Audio & Video)"]
        WS["Socket.IO Server\n(Rooms: user:<id> & request:<id>)"]
        AuthMW["JWT & Multer Middleware"]
        OTP["OTP Service\n(nodemailer + Gmail SMTP)"]
        RAG["RAG Pipeline\n(ragService.js: Stemmed Retrieval + WHO/Red Cross Guide)"]
        Geo["Geo & Notification Service\n(5 km Haversine Alert Fan-Out)"]

        Express --> AuthMW
        Express --> OTP
        Express --> RAG
        Express --> Geo
        Geo --> WS
        RAG --> WS
    end

    subgraph DB["Neon Serverless PostgreSQL"]
        Tables["users · email_otps · help_requests · help_responses\nchat_messages · notifications · rag_knowledge_docs · help_completions"]
        SQLFn["haversine_km(lat1, lon1, lat2, lon2)"]
    end

    Net <-->|"HTTPS / REST + JSON + Multipart"| Express
    Net <-->|"WebSocket (Real-Time Alerts & Chat)"| WS
    Express <-->|"TLS Pool (pg)"| DB
    WS <-->|"TLS Pool (pg)"| DB
    OTP -->|"SMTP TLS (Port 587)"| Inbox["User Email Inbox"]
```

### How Everything Connects at Runtime
- **Single-Origin Serving on `http://localhost:4000`**: Express serves the compiled Flutter Web bundle (`frontend/build/web`) at `/`, uploaded media files at `/uploads/`, REST endpoints under `/api/*`, health checks at `/health`, and WebSocket upgrades at `/socket.io/`.
- **Mobile & Desktop Apps**: The exact same Flutter codebase runs natively on Android (`10.0.2.2:4000` for emulator or LAN IP for physical phone), iOS, macOS Desktop, and Chrome Web.

---

## 2. How We Built Aegis (Step-by-Step Journey)

1. **Database & Geospatial Foundation (`backend/db/schema.sql`)**:
   - Designed a normalized PostgreSQL schema with UUID primary keys (`gen_random_uuid()`) and implemented a pure-SQL `haversine_km()` function so 5 km radius queries run on any standard PostgreSQL 13+ host (including Neon) without requiring the PostGIS extension.
2. **Node.js REST + Real-Time Socket.IO Backend (`backend/src/`)**:
   - Built JWT authentication, Multer audio/video upload handling, 5 km notification fan-out, helper response tracking, and Socket.IO chat rooms (`user:<id>` for alerts and `request:<id>` for group coordination).
3. **Flutter Multi-Platform Frontend (`frontend/lib/`)**:
   - Scaffolded Android and iOS targets, then expanded to Web and macOS Desktop by replacing `dart:io` file/platform calls with cross-platform `Uint8List` byte uploads and `defaultTargetPlatform`.
4. **Neon Serverless PostgreSQL Connection (`backend/.env`, `backend/db/migrate.js`)**:
   - Connected the backend to Neon PostgreSQL over SSL (`PGSSL=true`), applied `schema.sql`, and verified live table creation and distance calculations.
5. **Admin Quick-Access + Email OTP Verification (`otpService.js`, `seedAdmin.js`)**:
   - Added a pre-seeded `admin` / `admin` NGO coordinator account for instant testing without verification, plus a 6-digit Email OTP flow powered by `nodemailer` + Gmail SMTP with PostgreSQL `NOW()` clock comparisons to eliminate client/server clock skew.
6. **Simple-Text RAG Care Guide (`ragService.js`)**:
   - Added a Retrieval-Augmented Generation (RAG) knowledge base (`rag_knowledge_docs`) seeded with 12 plain-language self-help guides grounded in **Red Cross**, **WHO**, **CDC**, and **Ready.gov** emergency guidelines so a person waiting alone gets immediate step-by-step instructions.
7. **Completed Help Records (`help_completions`)**:
   - Added persistent audit & impact records capturing responder count, response time in minutes, outcome (`helped`, `completed`, `referred_to_clinic`, `partial_aid`), and resolution notes.
8. **Calm Botanical Green UI & Location Hardening**:
   - Designed an emerald/sage botanical theme (`#0C442E` → `#17704B` → `#2D9669`), custom-painted animated aurora backdrop (`CalmAuroraBackground`), concentric radar ripple sweep (`_SereneRadarPainter`), staggered `CalmFadeSlide` cards, and resilient GPS handling (`getLastKnownPosition` fallback + manual coordinate dialog for testing 5 km radius on desktop/web).

---

## 3. Technology Stack — What We Used, Why, & How It Works

### Frontend (Flutter & Dart)

| Technology | Why We Used It | What It Does & How It Works |
| :--- | :--- | :--- |
| **Flutter & Material UI (`material_ui`)** | One codebase runs across Android, iOS, Web, and macOS with smooth 60fps custom animations. | Renders all screens, navigation (`HomeShell`), frosted cards, gradients, and `CustomPainter` animations (`CalmAuroraBackground`, `_SereneRadarPainter`). |
| **`geolocator`** | Cross-platform access to device GPS hardware and browser Geolocation API. | `LocationService` checks/requests location permissions, fetches high-accuracy coordinates (8s timeout), falls back to `getLastKnownPosition()` on mobile, and supports manual coordinates for desktop/web testing. |
| **`http` & `http_parser`** | Lightweight REST client supporting both JSON and `MultipartRequest` file uploads. | `ApiService` attaches `Bearer <JWT>` headers and uploads recorded audio/video bytes via `http.MultipartFile.fromBytes(...)` so uploads work identically on Web and Mobile. |
| **`socket_io_client`** | Seamless real-time duplex communication matching the Node.js `socket.io` v4 server. | `SocketService` connects with the user's JWT, emits `update_location` and `join_request_chat`, and broadcasts `nearbyAlerts`, `helperJoined`, and `chatMessages` streams to the UI. |
| **`record` & `audioplayers`** | Enables voice SOS messages for people who cannot type during an emergency. | `record` captures AAC/M4A (or WebM on Web) audio from the microphone; `audioplayers` streams the saved audio back from `/uploads/audio/...`. |
| **`image_picker` & `video_player`** | Captures and plays video help messages directly inside the app. | `image_picker` records up to 2-minute camera videos or selects existing clips; `video_player` renders inline network video playback on the Case Detail screen. |
| **`shared_preferences`** | Fast, local key-value persistence across platforms. | Stores the user's JWT session token and customizable backend server URL (`aegis_base_url`). |
| **`path_provider` & `intl`** | Temp file paths for mobile audio recording and readable timestamps. | `path_provider` supplies temporary directories on mobile; `intl` formats message and alert timestamps (`h:mm a`, `MMM d`). |

### Backend (Node.js)

| Technology | Why We Used It | What It Does & How It Works |
| :--- | :--- | :--- |
| **Node.js (v26) + Express 4** | Fast, event-driven runtime ideal for concurrent REST, file uploads, and WebSockets. | Serves the REST API (`/api/*`), static Flutter Web frontend (`frontend/build/web`), and uploaded media (`/uploads`). |
| **Socket.IO 4 (`socket.io`)** | Built-in rooms, automatic reconnection, and clean handshake auth on top of WebSockets. | Authenticates sockets via JWT, places each user in `user:<id>` for instant 5 km alerts, and creates `request:<id>` rooms for helper coordination chats. |
| **`pg` (`node-postgres`)** | Official, zero-ORM PostgreSQL driver giving full control over SQL & Haversine math. | Uses a `Pool` configured via `DATABASE_URL` (with TLS/SSL for Neon) to execute parameterized queries safely against SQL injection. |
| **`bcryptjs` & `jsonwebtoken`** | Industry-standard stateless auth and irreversible password hashing. | Hashes passwords with cost factor 10 (`bcrypt.hash`) and issues 30-day signed JWTs checked by `requireAuth` middleware and Socket.IO handshake middleware. |
| **`multer`** | Streaming `multipart/form-data` parser for Node.js. | Validates audio/video MIME types and extensions, enforces a 50 MB size limit, and saves media under `backend/uploads/audio/` and `backend/uploads/video/`. |
| **`nodemailer`** | Standard SMTP client for sending verification codes. | Connects to Gmail SMTP (`SMTP_SERVICE=gmail` + App Password) or any custom SMTP server to deliver 6-digit HTML/text OTP emails, with a fast `dev_console` fallback when unconfigured. |
| **`dotenv` & `cors`** | Clean environment configuration and cross-origin support for mobile/web clients. | Loads Neon DB URL, JWT secret, radius defaults, and SMTP settings from `backend/.env`. |
| **Node Built-in Test Runner (`node --test`)** | Zero external test framework overhead. | Runs unit & integration API tests (`backend/tests/api.test.js`) against an in-memory mock `pg` pool covering Haversine math, OTP registration, 5 km filtering, uploads, RAG, chat, and completion records. |

### Database & AI / RAG Layer

| Technology | Why We Used It | What It Does & How It Works |
| :--- | :--- | :--- |
| **Neon Serverless PostgreSQL** | Managed cloud PostgreSQL with SSL, zero-ops scaling, and built-in `gen_random_uuid()`. | Persists users, OTPs, requests, responses, chat logs, alerts, RAG knowledge documents, and completion records. |
| **SQL `haversine_km()`** | Accurate spherical distance calculation inside SQL without needing PostGIS. | Computes great-circle distance in km between `(lat1, lon1)` and `(lat2, lon2)` using Earth radius `6371.0 km` and `ASIN(SQRT(...))` clamping to prevent floating-point domain errors. |
| **RAG Pipeline (`ragService.js`)** | Provides reliable, factual emergency guidance in milliseconds with zero risk of LLM hallucinations or local model hangs. | Stores 12 curated WHO/Red Cross/CDC/Ready.gov guides in `rag_knowledge_docs`, tokenizes + stems queries (e.g., `fractured` → `fractur`), ranks documents by overlap + keyword boost + category boost, and synthesizes simple numbered steps (with optional Gemini enhancement via `GEMINI_API_KEY` / `GEMINI_MODEL`, always passed through input/output guardrails in `backend/src/guardrails/` and falling back to the built-in guide on any block, rate limit or error). |

---

## 4. PostgreSQL Database Design

```mermaid
erDiagram
    users ||--o{ help_requests : creates
    users ||--o{ help_responses : offers_help
    users ||--o{ chat_messages : sends
    users ||--o{ notifications : receives
    help_requests ||--o{ help_responses : has
    help_requests ||--o{ chat_messages : contains
    help_requests ||--o{ notifications : triggers
    help_requests ||--o| help_completions : completes_into

    users {
        uuid id PK
        varchar email UK
        text password_hash
        varchar full_name
        varchar phone
        varchar role
        boolean is_email_verified
        boolean is_available_to_help
        double latitude
        double longitude
        timestamptz last_location_at
    }
    email_otps {
        uuid id PK
        varchar email
        varchar otp_code
        timestamptz expires_at
        timestamptz verified_at
    }
    help_requests {
        uuid id PK
        uuid requester_id FK
        varchar title
        text description
        varchar category
        varchar urgency
        varchar status
        double latitude
        double longitude
        double radius_km
        varchar media_type
        text media_url
    }
    help_responses {
        uuid id PK
        uuid request_id FK
        uuid helper_id FK
        varchar status
        integer eta_minutes
        text note
    }
    chat_messages {
        uuid id PK
        uuid request_id FK
        uuid sender_id FK
        text message_text
        varchar message_type
    }
    notifications {
        uuid id PK
        uuid user_id FK
        uuid request_id FK
        varchar type
        double distance_km
        boolean is_read
    }
    rag_knowledge_docs {
        uuid id PK
        varchar slug UK
        varchar category
        varchar title
        text content
        text_arr keywords
        varchar source_citation
    }
    help_completions {
        uuid id PK
        uuid request_id UK
        uuid requester_id FK
        uuid primary_helper_id FK
        uuid_arr helper_ids
        integer helpers_count
        varchar outcome
        text resolution_notes
        integer response_time_minutes
        uuid completed_by FK
    }
```

---

## 5. Core Feature Workflows in Detail

### A. Registration & Email OTP Verification
1. User enters Name, Email ID, Password, optional Phone, and Role in Flutter (`AuthScreen`), then taps **Send Verification OTP**.
2. `POST /api/auth/send-otp` checks that the email isn't already taken, generates a 6-digit cryptographic OTP (`crypto.randomInt`), saves it in `email_otps` with `expires_at = NOW() + INTERVAL '15 minutes'`, and emails it via `nodemailer` SMTP.
3. User clicks **Verify** (`POST /api/auth/verify-otp`) or **Verify OTP & Create Account** (`POST /api/auth/register`). Expiration is checked inside PostgreSQL (`expires_at < NOW()`), avoiding any local-vs-cloud clock skew.
4. For instant testing/admin access, **`admin` / `admin`** is seeded automatically as an `ngo_coordinator` (`is_email_verified = TRUE`) and accessible via the **Quick Admin Login** button.

### B. GPS Discovery & 5 km Alert Fan-Out
1. `LocationService` retrieves device/browser GPS coordinates (or accepts manual coordinates on desktop/web) and sends them to `PATCH /api/auth/location` and Socket.IO `update_location`.
2. When a person creates a help request (`POST /api/requests`), `notifyNearbyUsers()` queries PostgreSQL for all users where `is_available_to_help = TRUE`, `id <> requester_id`, and `haversine_km(latitude, longitude, reqLat, reqLon) <= radius_km` (default `5 km`).
3. Each matching user gets a persistent row in `notifications` AND a live `nearby_help_alert` event over Socket.IO (`user:<id>`).

### C. Audio & Video Help Messages
- Requesters can record an audio note (`record`) or record/pick a video (`image_picker`) right inside `CreateRequestScreen`.
- `ApiService.createHelpRequest()` posts the media bytes as `multipart/form-data` (`field: 'media'`).
- Multer saves the file under `backend/uploads/audio/` or `backend/uploads/video/`, and PostgreSQL stores `media_type` (`audio` / `video`) and `media_url` so responders can play it inline via `MediaPlayerCard`.

### D. RAG Care Guide (Instant Interim Guidance)
1. Immediately on `POST /api/requests` (or when opening an older request via `GET /api/requests/:id`), `ragService.js` tokenizes and stems the request's title + description (e.g., `"fractured"` → `"fractur"`), retrieves the top 2 matching guides from `rag_knowledge_docs`, and posts a `rag_suggestion` message into `chat_messages`.
2. The requester sees the calm, numbered **Aegis Care Guide** card immediately on the Case Detail screen AND inside the chatbox, and can ask follow-up questions anytime via `POST /api/chat/:requestId/rag-suggest`.

### E. Helper Acceptance, Group Chatbox & Saved Completion Records
1. A nearby responder taps **"I'm Coming to Help"** (`POST /api/requests/:id/respond`), enters an optional ETA/note, and joins `help_responses`.
2. Both the requester and all joined helpers gain access to the `request:<id>` Socket.IO room (`ChatScreen`) to coordinate via text messages and one-tap GPS pings.
3. Once aid is delivered, either the requester, a helper, or an NGO coordinator taps **"Mark Helped & Save Record"** (`POST /api/requests/:id/complete`). This marks `help_requests.status = 'resolved'`, updates `help_responses` to `'completed'`, calculates `response_time_minutes`, and stores a permanent record in `help_completions` viewable under the **Helped** tab on the home radar.

---

## 6. Complete API & WebSocket Reference

### REST Endpoints

| Group | Method & Path | Auth | Purpose |
| :--- | :--- | :--- | :--- |
| **System** | `GET /health` | Public | Server & Neon PostgreSQL health check |
| **Auth** | `GET /api/auth/smtp-status` | Public | Returns `{ smtp_configured: boolean }` |
| **Auth** | `POST /api/auth/send-otp` | Public | Generates & emails 6-digit registration OTP |
| **Auth** | `POST /api/auth/verify-otp` | Public | Verifies 6-digit OTP against PostgreSQL clock |
| **Auth** | `POST /api/auth/register` | Public | Verifies OTP & creates user, returns JWT |
| **Auth** | `POST /api/auth/login` | Public | Signs in by email ID (or `admin` / `admin`), returns JWT |
| **Auth** | `GET /api/auth/me` | Bearer | Returns authenticated user profile |
| **Auth** | `PATCH /api/auth/location` | Bearer | Updates GPS coordinates, availability & FCM token |
| **Requests** | `POST /api/requests` | Bearer | Creates help request (multipart audio/video), triggers RAG & 5 km alerts |
| **Requests** | `GET /api/requests/nearby` | Bearer | Lists open/in-progress requests within `radius_km` (default `5`) |
| **Requests** | `GET /api/requests/mine` | Bearer | Lists requests created by or joined by current user |
| **Requests** | `GET /api/requests/records/completed` | Bearer | Lists saved records from `help_completions` |
| **Requests** | `GET /api/requests/:id` | Bearer | Returns request details, helpers list, completion record & RAG guide |
| **Requests** | `POST /api/requests/:id/respond` | Bearer | Joins as a helper ("I'm Coming to Help") & unlocks chat |
| **Requests** | `PATCH /api/requests/:id/respond` | Bearer | Updates helper status (`coming`, `arrived`, `completed`, `cancelled`) |
| **Requests** | `POST /api/requests/:id/complete` | Bearer | Marks case resolved & saves permanent `help_completions` record |
| **Requests** | `PATCH /api/requests/:id/status` | Bearer | Requester updates status (`resolved`, `cancelled`, etc.) |
| **Chat** | `GET /api/chat/:requestId/messages` | Bearer | Fetches chat history + system & RAG messages |
| **Chat** | `POST /api/chat/:requestId/messages` | Bearer | Sends text or GPS ping message to room |
| **Chat** | `POST /api/chat/:requestId/rag-suggest` | Bearer | Generates an on-demand RAG Care Guide response in chat |
| **Alerts** | `GET /api/notifications` | Bearer | Lists user's notifications & unread count |
| **Alerts** | `PATCH /api/notifications/:id/read` | Bearer | Marks single notification read |
| **Alerts** | `PATCH /api/notifications/read-all` | Bearer | Marks all user notifications read |

### Socket.IO Events
- **Client → Server**: `update_location`, `join_request_chat`, `leave_request_chat`, `send_chat_message`
- **Server → Client**: `nearby_help_alert`, `helper_joined_alert`, `chat_message`, `helper_status_updated`, `request_status_updated`

---

## 7. Project Directory Structure

```text
Aegis/
├── README.md
├── .gitignore
├── backend/
│   ├── package.json
│   ├── .env.example
│   ├── .env                          # Local secrets (git-ignored: Neon DB URL, JWT, SMTP)
│   ├── db/
│   │   ├── schema.sql                # PostgreSQL tables + haversine_km() function
│   │   └── migrate.js                # Applies schema, seeds admin & 12 RAG docs
│   ├── public/
│   │   └── index.html                # Fallback web client if Flutter build/web is absent
│   ├── src/
│   │   ├── config/
│   │   │   ├── env.js                # Environment loader
│   │   │   └── db.js                 # pg Pool + connection health helper
│   │   ├── middleware/
│   │   │   ├── auth.js               # JWT sign/verify + requireAuth
│   │   │   └── upload.js             # Multer audio/video disk storage
│   │   ├── routes/
│   │   │   ├── auth.js
│   │   │   ├── requests.js
│   │   │   ├── chat.js
│   │   │   └── notifications.js
│   │   ├── services/
│   │   │   ├── otpService.js         # 6-digit OTP generation, SMTP & verification
│   │   │   ├── ragService.js         # 12-doc WHO/Red Cross RAG pipeline
│   │   │   ├── notificationService.js# 5 km nearby query + Socket.IO emission
│   │   │   └── seedAdmin.js          # Seeds default admin/admin coordinator
│   │   ├── socket/index.js           # Socket.IO server & rooms
│   │   ├── utils/geo.js              # Coordinate validation & Haversine JS helper
│   │   ├── app.js                    # Express app factory
│   │   └── server.js                 # HTTP + Socket.IO bootstrap
│   └── tests/
│       └── api.test.js               # Automated backend test suite
└── frontend/
    ├── pubspec.yaml
    ├── android/ & ios/ & web/ & macos/
    ├── test/widget_test.dart
    └── lib/
        ├── main.dart
        ├── config/app_config.dart
        ├── models/
        │   ├── user.dart
        │   ├── help_request.dart
        │   ├── chat_message.dart
        │   └── app_notification.dart
        ├── services/
        │   ├── api_service.dart
        │   ├── location_service.dart
        │   └── socket_service.dart
        ├── theme/aegis_theme.dart
        ├── widgets/
        │   ├── calm_aurora_background.dart
        │   ├── calm_motion.dart
        │   ├── media_player_card.dart
        │   └── request_card.dart
        └── screens/
            ├── auth_screen.dart
            ├── home_shell.dart
            ├── nearby_feed_screen.dart
            ├── create_request_screen.dart
            ├── request_detail_screen.dart
            ├── chat_screen.dart
            ├── notifications_screen.dart
            └── profile_screen.dart
```

---

## 8. Setup, Configuration & Running Locally

### 1. Backend & Database Setup
1. Install dependencies:
   ```bash
   cd /Users/dheeru/Desktop/Aegis/backend
   npm install
   ```
2. Configure `backend/.env` (copy from `backend/.env.example` if starting fresh):
   - Set `DATABASE_URL` to your PostgreSQL / Neon connection string (and `PGSSL=true` for Neon).
   - For real Gmail OTP emails, set `SMTP_SERVICE=gmail`, `SMTP_USER=your_gmail@gmail.com`, `SMTP_PASS=your_16_char_app_password`, `SMTP_FROM=Aegis <your_gmail@gmail.com>`.
3. Apply schema & seed default `admin` + RAG knowledge docs:
   ```bash
   npm run db:migrate
   ```
4. Run the backend server:
   ```bash
   npm run dev
   ```
   Open **`http://localhost:4000`** in your browser to use the compiled Flutter Web app served directly by Express, or check **`http://localhost:4000/health`**.

### 2. Running Flutter Directly (Chrome, macOS, Android, iOS)
```bash
cd /Users/dheeru/Desktop/Aegis/frontend
flutter pub get
flutter run -d chrome    # or: macos / android / ios
```
- **Physical Phone on Wi-Fi**: Find your Mac IP (`ipconfig getifaddr en0`), tap the network icon on the sign-in screen (or **Profile → Backend Server URL**), and enter `http://<YOUR_MAC_IP>:4000`.
- **Rebuilding Web Bundle** (if you edit Flutter code and want `http://localhost:4000` updated):
  ```bash
  cd /Users/dheeru/Desktop/Aegis/frontend && flutter build web
  ```

### 3. Running Automated Tests
```bash
# Backend unit & integration tests
cd /Users/dheeru/Desktop/Aegis/backend && NODE_ENV=test npm test

# Flutter static analysis & widget tests
cd /Users/dheeru/Desktop/Aegis/frontend && flutter analyze && flutter test
```
