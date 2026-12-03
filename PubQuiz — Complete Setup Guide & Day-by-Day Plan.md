# PubQuiz — Complete Setup Guide & Day-by-Day Plan

Dec 3, 2026 · @Joey

## 1. Overview and assumptions

You build one PubQuiz system with one shared MariaDB database, two interchangeable REST APIs (Node.js and Spring Boot), and four frontends (web, JavaFX desktop, Android, iOS). Everything lives in one GitHub monorepo, checked by GitHub Actions, with the OpenAPI docs published on GitHub Pages.

**Assumptions this plan is built on (change them if your teachers say otherwise):**

- **Final deadline: Friday 28 May 2027**, the last school day before the Pentecost break (29 May – 6 June). The brief gives no date, so ask in class and shift the calendar in section 16 if needed.
- **BASDO3 model validation:** CDM + PDM shown to the teacher by **Friday 22 January 2027** (the brief requires a feedback round before implementation).
- **Framework approvals** (web framework, Android libs, iOS libs) asked for in the **first week**, because the brief requires teacher validation before you use them.
- **Work rhythm:** weekdays only, about 1.5 h on a normal day, nothing on weekends, nothing during school holidays or public holidays.
- **Holidays skipped** (official Luxembourg 2026/27 calendar): Christmas 19 Dec 2026 – 3 Jan 2027, Carnival 6 – 14 Feb 2027, Easter 27 Mar – 11 Apr 2027, Labour Day 1 May (Saturday), Ascension Thu 6 May 2027, Whit Monday 17 May 2027. Source: [guichet.public.lu school calendar](https://guichet.public.lu/en/entreprises/outils/calendrier-scolaire.html).
- **You work solo** on everything. If you are in a team, split by component (section 2 shows the seams) and keep the calendar.
- **You need a Mac for iOS** (Xcode only runs on macOS). If you have none, ask the MOBAP teacher on day 1 about school Macs.

**What each course grades:**

| Course | Deliverable | Where in this guide |
| --- | --- | --- |
| FUWEB | OpenAPI 3 spec + public docs, Node.js API with JWT register/login, framework-based responsive web frontend | 6, 7, 9 |
| JAVA3 | Spring Boot API (same DB, same contract), classic Java desktop app, Android app | 8, 10, 11 |
| BASDO3 | CDM, PDM (Workbench), JSON stored procedures, security, transactions, audit trail, docs, test scripts, screencast | 5, 14, 15 |
| MOBAP | iOS app (EN + FR/DE, responsive, JWT, storage best practice), mock-ups, docs, video | 12, 15 |

The one rule that shapes everything: **both APIs must be swappable under every frontend with zero changes.** So the OpenAPI file is the contract, written first, and both APIs are tested against it.

## 2. Architecture and tech stack

One database, one contract, two API implementations, four clients. Every client talks only to `/api/v1/...` as defined in `openapi.yaml`; the stored procedures are the only code that touches tables.

&#91;embedded content: PubQuiz architecture · 4 clients, 1 contract, 2 APIs, 1 database\]

Because both APIs only translate HTTP into the same procedure calls, any client can point at either one.

### 2.1 Stack decisions

| Layer | Choice | Why | Needs teacher OK? |
| --- | --- | --- | --- |
| Database | MySQL 8.4 LTS (MariaDB 11.4+ also works) | Works natively with MySQL Workbench (PDM is required in Workbench); has `JSON_SCHEMA_VALID()` for JSON schema validation | No |
| FUWEB API | Node.js 22 LTS, Express 5, `mysql2`, `jsonwebtoken`, `bcrypt`, `express-openapi-validator` | The validator rejects any request/response that breaks `openapi.yaml`, so the contract is enforced in code | No (Node is allowed) |
| JAVA3 API | Java 21, Spring Boot 3.x, Spring Web, Spring Security, Spring JDBC (`SimpleJdbcCall`), `jjwt` | Same JWT secret + same JSON = interchangeable | No (Spring Boot is allowed) |
| Web frontend | React 19 + Vite + TypeScript, React Router, TanStack Query, Tailwind CSS, `openapi-typescript` | Responsive, typed API client generated from the spec | **Yes, ask week 1** |
| Desktop | JavaFX 21 + Maven, `java.net.http.HttpClient`, Jackson | "Classical Java application" | Confirm JavaFX is fine |
| Android | Kotlin, Jetpack Compose, Retrofit + OkHttp, kotlinx.serialization, DataStore, ML Kit barcode scanner | Modern standard; QR join | **Yes, ask week 1** |
| iOS | Swift + SwiftUI, URLSession async/await, Keychain, String Catalogs (EN + FR), AVFoundation QR | Only Apple frameworks, so approval is easy | Confirm "no third-party frameworks" |
| API docs | Redocly CLI (lint + HTML build) published to GitHub Pages, plus Swagger UI | Public URL for Moodle | No |
| Hosting | Docker Compose on your school Ubuntu server, Caddy as reverse proxy with HTTPS | One command to deploy both APIs + DB | No |

### 2.2 Roles and authentication

- **Organiser:** `POST /auth/register` and `POST /auth/login` return a JWT with `role: "organiser"`. Required by FUWEB and JAVA3.
- **Participant (guest):** `POST /sessions/{code}/join` with `{ "pseudonym": "..." }` returns a short-lived JWT with `role: "participant"`, `sessionId`, `participantId`. No permanent account, as the brief says.
- Both APIs sign with **HS256 and the same `JWT_SECRET`**, same claims, same expiry. That is what makes a token from Node valid on Spring and vice versa.

### 2.3 Real-time without pain (the key design decision)

WebSockets differ between Express and Spring (Socket.IO vs STOMP), which would break interchangeability. Use **server-authoritative state + polling** instead:

- `GET /sessions/{code}/state` returns `status` (`WAITING`, `IN_PROGRESS`, `COMPLETED`, the brief's three states), `phase` (`NONE`, `OPEN`, `CLOSED` for the current question), `version`, `serverTime`, the current question **without** the correct answer, `openedAt`, `closesAt`, and participant count.
- Clients poll every 1 s. They compute the countdown from `closesAt - serverTime`, so every phone shows the same timer.
- Submissions are judged by the database: the procedure rejects any answer received after `closes_at`. No client can cheat the timer.
- Optional upgrade if you have time: `GET /sessions/{code}/events` as Server-Sent Events, which Express and Spring both do natively.

### 2.4 Who can do what in each client

The brief says every frontend must give access to **all** features, so every client supports both roles: organiser (login, events, questions, start/next/finish, live dashboard, leaderboard) and participant (join by code or QR, pseudonym, answer, see leaderboard). The QR code is shown by the organiser screen and encodes `pubquiz://join?code=ABC123` plus the plain code.

## 3. Phase 0 — Root folder, monorepo and GitHub

One repo called `pubquiz` holds everything, so one push runs all checks and teachers get one link.

### 3.1 Install the tools (once)

| Tool | Version | Check command |
| --- | --- | --- |
| Git | 2.4x | `git --version` |
| GitHub CLI | latest | `gh --version` then `gh auth login` |
| Node.js | 22 LTS (via `nvm` or `fnm`) | `node -v` |
| JDK | Temurin 21 | `java -version` |
| Maven | 3.9+ (or use the wrapper `./mvnw`) | `mvn -v` |
| Docker Desktop / Engine + Compose | latest | `docker compose version` |
| MySQL Workbench | 8.x | open it |
| IntelliJ IDEA (Community or Ultimate via student pack) | latest | — |
| Android Studio | latest stable | — |
| Xcode (Mac only) | latest | `xcodebuild -version` |
| VS Code + extensions: ESLint, Prettier, OpenAPI (42Crunch), Redocly | latest | — |

Tip: claim the **GitHub Student Developer Pack** for free IntelliJ Ultimate and private repos with Actions minutes.

### 3.2 Create the root folder and skeleton

```bash
mkdir pubquiz && cd pubquiz
git init -b main

mkdir -p .github/workflows .github/ISSUE_TEMPLATE \
  api-spec \
  database/{schema,procedures,seed,tests,backup} \
  api-node api-spring web desktop android ios \
  deploy docs/{basdo3,mobap,fuweb,java3,mockups,screenshots}

touch README.md .editorconfig .gitignore .gitattributes \
  api-spec/openapi.yaml api-spec/redocly.yaml \
  deploy/docker-compose.yml deploy/.env.example deploy/Caddyfile
```

Target layout:

```text
pubquiz/
├── .github/
│   ├── workflows/          # CI (section 4)
│   ├── ISSUE_TEMPLATE/
│   └── pull_request_template.md
├── api-spec/               # openapi.yaml = THE contract
├── database/
│   ├── schema/             # 01_schema.sql, 02_users_grants.sql
│   ├── procedures/         # one .sql per stored procedure
│   ├── seed/               # demo data
│   ├── tests/              # SQL test scripts (BASDO3)
│   └── backup/             # backup.sh, restore.sh
├── api-node/               # FUWEB API
├── api-spring/             # JAVA3 API
├── web/                    # React frontend
├── desktop/                # JavaFX app
├── android/                # Android Studio project
├── ios/                    # Xcode project
├── deploy/                 # docker-compose, Caddyfile, .env.example
└── docs/                   # final documentation per course
```

### 3.3 Fill the root files

`.gitignore` (root, covers every stack):

```gitignore
# OS / IDE
.DS_Store
Thumbs.db
.idea/
*.iml
.vscode/*
!.vscode/extensions.json

# Secrets
.env
*.env
!*.env.example

# Node
node_modules/
dist/
coverage/

# Java / Maven / Gradle
target/
build/
.gradle/
local.properties

# Android
*.apk
*.aab
captures/

# iOS
ios/**/xcuserdata/
ios/**/DerivedData/
*.xcuserstate

# Docs build
api-spec/dist/

# DB dumps
database/backup/*.sql.gz
```

`.editorconfig`:

```ini
root = true

[*]
charset = utf-8
end_of_line = lf
indent_style = space
indent_size = 2
insert_final_newline = true
trim_trailing_whitespace = true

[*.{java,kt,swift,sql}]
indent_size = 4
```

`.gitattributes`:

```text
* text=auto eol=lf
*.sh text eol=lf
*.bat text eol=crlf
*.png binary
*.jpg binary
*.mwb binary
```

`README.md` starter: project name, one-line description, links (API docs URL, Moodle), a table of folders, and "How to run locally" (filled in section 13).

### 3.4 Create the GitHub repo and push

```bash
git add .
git commit -m "chore: initial monorepo skeleton"
gh repo create pubquiz --public --source=. --remote=origin --push
```

Public is simplest because the API docs must be public anyway. If you want the code private, keep the repo private and publish docs from a separate public `pubquiz-docs` repo (section 6.4).

### 3.5 Repo settings (5 minutes in the browser)

1. **Settings → General:** enable Issues; disable Wiki; allow squash merging only; tick "Automatically delete head branches".
2. **Settings → Pages:** Source = **GitHub Actions**.
3. **Settings → Secrets and variables → Actions:** add `JWT_SECRET_TEST` (any 64-char random string, e.g. `openssl rand -hex 32`), later `SSH_HOST`, `SSH_USER`, `SSH_KEY` for deploys.
4. **Settings → Rules → Rulesets → New branch ruleset** for `main`: require a pull request, require status checks to pass (add them after section 4 has run once), block force pushes.
5. **Projects → New project → Board:** columns Backlog / This week / Doing / Done. Turn every row of section 16 into an issue (or just the weekly goals if you are lazy).

### 3.6 Branch and commit conventions

- Branches: `feat/db-schema`, `feat/node-auth`, `fix/timer-drift`, `docs/basdo3`.
- Commits: Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`, `chore:`, `ci:`). Your git log then doubles as a progress journal for the teachers.
- Workflow even when solo: branch → push → PR → CI green → squash merge. It costs 30 seconds and protects `main`.

`.github/pull_request_template.md`:

```markdown
## What

## Why

## How to test

- [ ] CI green
- [ ] openapi.yaml updated if the API changed
- [ ] Docs updated if behaviour changed
```

## 4. GitHub Actions — CI/CD

One workflow per component, each triggered only when its folder changes, plus one contract workflow that proves both APIs behave identically, one that publishes the docs, and one that deploys. Create them **empty-but-green early** (week 1) and let them grow with the code.

| Workflow file | Runs when | What it does |
| --- | --- | --- |
| `spec.yml` | `api-spec/**` changes | Lints `openapi.yaml` with Redocly |
| `db.yml` | `database/**` changes | Spins up MySQL, builds schema + procedures, runs SQL test scripts |
| `api-node.yml` | `api-node/**`, `database/**` | Lint + unit + integration tests against real MySQL |
| `api-spring.yml` | `api-spring/**`, `database/**` | `mvn verify` against real MySQL |
| `contract.yml` | either API or spec changes | Runs the same test suite against Node **and** Spring |
| `web.yml` | `web/**` | Lint, type-check, build |
| `desktop.yml` | `desktop/**` | `mvn package` |
| `android.yml` | `android/**` | Unit tests + debug APK artifact |
| `ios.yml` | `ios/**` | Build for simulator on macOS runner |
| `docs.yml` | push to `main` touching `api-spec/**` or `docs/**` | Builds Redoc + Swagger UI, deploys to GitHub Pages |
| `deploy.yml` | tag `v*` or manual | SSH to school server, `docker compose up -d --build` |

### 4.1 `spec.yml`

```yaml
name: spec
on:
  push:
    paths: ["api-spec/**"]
  pull_request:
    paths: ["api-spec/**"]
jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 22 }
      - run: npx @redocly/cli@latest lint api-spec/openapi.yaml --config api-spec/redocly.yaml
```

### 4.2 `db.yml` (BASDO3 test scripts run on every push)

```yaml
name: db
on:
  push:
    paths: ["database/**"]
  pull_request:
    paths: ["database/**"]
jobs:
  test:
    runs-on: ubuntu-latest
    services:
      mysql:
        image: mysql:8.4
        env:
          MYSQL_ROOT_PASSWORD: root
          MYSQL_DATABASE: pubquiz
        ports: ["3306:3306"]
        options: >-
          --health-cmd="mysqladmin ping -h 127.0.0.1 -proot"
          --health-interval=5s --health-timeout=5s --health-retries=20
    env:
      DB_HOST: 127.0.0.1
      DB_USER: root
      DB_PASS: root
      DB_NAME: pubquiz
    steps:
      - uses: actions/checkout@v4
      - run: bash database/build.sh
      - run: bash database/tests/run_tests.sh
```

### 4.3 `api-node.yml`

```yaml
name: api-node
on:
  push:
    paths: ["api-node/**", "database/**", "api-spec/**"]
  pull_request:
    paths: ["api-node/**", "database/**", "api-spec/**"]
jobs:
  test:
    runs-on: ubuntu-latest
    services:
      mysql:
        image: mysql:8.4
        env: { MYSQL_ROOT_PASSWORD: root, MYSQL_DATABASE: pubquiz }
        ports: ["3306:3306"]
        options: >-
          --health-cmd="mysqladmin ping -h 127.0.0.1 -proot"
          --health-interval=5s --health-timeout=5s --health-retries=20
    env:
      DB_HOST: 127.0.0.1
      DB_USER: root
      DB_PASS: root
      DB_NAME: pubquiz
      JWT_SECRET: ${{ secrets.JWT_SECRET_TEST }}
    defaults:
      run: { working-directory: api-node }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 22
          cache: npm
          cache-dependency-path: api-node/package-lock.json
      - run: bash ../database/build.sh
      - run: npm ci
      - run: npm run lint
      - run: npm test
```

### 4.4 `api-spring.yml`

Same `services:` and `env:` block as above, then:

```yaml
    defaults:
      run: { working-directory: api-spring }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 21, cache: maven }
      - run: bash ../database/build.sh
      - run: ./mvnw -B verify
```

### 4.5 `contract.yml` (proves interchangeability)

Create a folder `contract-tests/` at the root: a tiny Node project (Vitest + `fetch`) whose tests only use `BASE_URL`. Every endpoint of `openapi.yaml` gets at least one happy-path and one error-path test. Responses are validated against the spec with `openapi-response-validator` or `ajv`.

```yaml
name: contract
on:
  push:
    paths: ["api-node/**", "api-spring/**", "api-spec/**", "contract-tests/**", "database/**"]
  pull_request:
    paths: ["api-node/**", "api-spring/**", "api-spec/**", "contract-tests/**", "database/**"]
jobs:
  contract:
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix:
        include:
          - { api: node,   port: 8081 }
          - { api: spring, port: 8082 }
    steps:
      - uses: actions/checkout@v4
      - name: Start DB and build schema
        working-directory: deploy
        run: |
          cp .env.example .env
          docker compose up -d db
          docker compose run --rm db-init
      - name: Start API
        working-directory: deploy
        run: docker compose up -d --build api-${{ matrix.api }}
      - name: Wait for API
        run: |
          for i in $(seq 1 60); do
            curl -fs http://localhost:${{ matrix.port }}/api/v1/health && exit 0
            sleep 2
          done
          docker compose -f deploy/docker-compose.yml logs; exit 1
      - uses: actions/setup-node@v4
        with: { node-version: 22 }
      - working-directory: contract-tests
        run: npm ci && BASE_URL=http://localhost:${{ matrix.port }}/api/v1 npm test
```

Both APIs listen on 8080 inside their container; the compose file (13.1) maps Node to host port 8081 and Spring to 8082, which is what the matrix uses.

### 4.6 `web.yml` and `desktop.yml`

```yaml
# web.yml (steps)
      - uses: actions/setup-node@v4
        with: { node-version: 22, cache: npm, cache-dependency-path: web/package-lock.json }
      - run: npm ci
        working-directory: web
      - run: npm run lint && npm run typecheck && npm run build
        working-directory: web

# desktop.yml (steps)
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 21, cache: maven }
      - run: ./mvnw -B package
        working-directory: desktop
```

### 4.7 `android.yml`

```yaml
name: android
on:
  push: { paths: ["android/**"] }
  pull_request: { paths: ["android/**"] }
jobs:
  build:
    runs-on: ubuntu-latest
    defaults:
      run: { working-directory: android }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 21 }
      - uses: gradle/actions/setup-gradle@v4
      - run: chmod +x gradlew
      - run: ./gradlew testDebugUnitTest assembleDebug
      - uses: actions/upload-artifact@v4
        with:
          name: pubquiz-debug-apk
          path: android/app/build/outputs/apk/debug/*.apk
```

The APK artifact is handy: teachers can download it from the Actions run without building anything.

### 4.8 `ios.yml`

```yaml
name: ios
on:
  push: { paths: ["ios/**"] }
  pull_request: { paths: ["ios/**"] }
jobs:
  build:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4
      - run: |
          xcodebuild -project ios/PubQuiz.xcodeproj -scheme PubQuiz \
            -destination 'generic/platform=iOS Simulator' \
            CODE_SIGNING_ALLOWED=NO build
```

macOS minutes cost 10x on private repos; on a public repo they are free. If private, trigger this one only on `workflow_dispatch` and pull requests.

### 4.9 `docs.yml` (public API docs on GitHub Pages)

```yaml
name: docs
on:
  push:
    branches: [main]
    paths: ["api-spec/**", "docs/**"]
  workflow_dispatch:
permissions:
  contents: read
  pages: write
  id-token: write
concurrency: { group: pages, cancel-in-progress: true }
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 22 }
      - run: |
          mkdir -p site/swagger
          npx @redocly/cli@latest build-docs api-spec/openapi.yaml -o site/index.html
          cp api-spec/openapi.yaml site/openapi.yaml
          cp api-spec/swagger.html site/swagger/index.html
      - uses: actions/upload-pages-artifact@v3
        with: { path: site }
  deploy:
    needs: build
    runs-on: ubuntu-latest
    environment: { name: github-pages, url: "${{ steps.d.outputs.page_url }}" }
    steps:
      - id: d
        uses: actions/deploy-pages@v4
```

Result: `https://<you>.github.io/pubquiz/` (Redoc), `/swagger/` (Swagger UI, try-it-out) and `/openapi.yaml` (raw spec). That last link is what you post on Moodle.

### 4.10 `deploy.yml`

```yaml
name: deploy
on:
  push: { tags: ["v*"] }
  workflow_dispatch:
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: appleboy/ssh-action@v1
        with:
          host: ${{ secrets.SSH_HOST }}
          username: ${{ secrets.SSH_USER }}
          key: ${{ secrets.SSH_KEY }}
          script: |
            cd ~/pubquiz && git pull --ff-only
            docker compose -f deploy/docker-compose.yml up -d --build
```

If the school server is only reachable from the school network or VPN, GitHub cannot SSH in. Then skip this workflow and deploy by hand with the same two commands.

### 4.11 After the first green run

Go back to the ruleset (3.5 step 4) and add `spec`, `db`, `api-node`, `api-spring`, `contract`, `web` as required checks. Add status badges to `README.md`: `![db](https://github.com/<you>/pubquiz/actions/workflows/db.yml/badge.svg)`.

## 5. Database (BASDO3)

The database owns all business rules: tables are never touched directly, every API call becomes one `CALL sp_...(actor, json)` that validates, runs in a transaction, writes an audit row and returns one standard JSON response. Build it first, because both APIs depend on it.

### 5.1 Conceptual Data Model (CDM)

Entities and relationships (draw this in your CDM tool — your own Modelizer Studio works well — or draw.io; export as PNG + PDF into `docs/basdo3/`):

| Entity | Key attributes | Relationships |
| --- | --- | --- |
| Organiser | email, password hash, display name | creates 0..n Questions, 0..n Events |
| Category | name | groups 0..n Questions |
| Question | text, time limit (s), points, archived | has 2..6 Answer Options; used in 0..n Events (via Event Question) |
| Answer Option | text, is correct, position | belongs to 1 Question |
| Event | title, venue, scheduled at, status | has 1..n Questions in an order; has 0..n Quiz Sessions |
| Event Question (association) | position, time limit override | links Event and Question |
| Quiz Session | code, status, phase, current position, opened at, closes at, version, locked | belongs to 1 Event; has 0..n Participants |
| Participant | pseudonym, team name (optional), removed, final score, final rank | joins 1 Session; makes 0..n Submissions |
| Submission | chosen option, submitted at, correct, points | by 1 Participant for 1 Question in 1 Session |
| Audit Log | when, actor type/id, action, entity, entity id, details | standalone (references by value, not FK, so it survives deletes) |

Scope decision to write in your docs: questions are **multiple choice** (true/false = 2 options). Open text answers are out of scope because they cannot be auto-scored.

### 5.2 Physical Data Model (MySQL Workbench)

1. Workbench → File → New Model → rename schema to `pubquiz`, default collation `utf8mb4_0900_ai_ci`.
2. Add EER Diagram, create the tables below, set PK/FK/UQ/NN, FK actions.
3. Save as `database/model/pubquiz.mwb` (commit it).
4. File → Export → Forward Engineer SQL CREATE Script → compare with `01_schema.sql` (keep the hand-written file as source of truth; Workbench output is for checking).
5. File → Export → Export as PNG → `docs/basdo3/pdm.png`.
6. **Show CDM + PDM to the teacher (deadline 22 Jan)**, note the feedback in `docs/basdo3/feedback.md`, apply it.

`database/schema/01_schema.sql`:

```sql
SET NAMES utf8mb4;
SET time_zone = '+00:00';

DROP DATABASE IF EXISTS pubquiz;
CREATE DATABASE pubquiz CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE pubquiz;

CREATE TABLE organiser (
  organiser_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  email          VARCHAR(254) NOT NULL,
  password_hash  CHAR(60)     NOT NULL,          -- bcrypt, hashed in the API
  display_name   VARCHAR(60)  NOT NULL,
  created_at     DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT uq_organiser_email UNIQUE (email),
  CONSTRAINT ck_organiser_email CHECK (email LIKE '%_@_%._%')
) ENGINE=InnoDB;

CREATE TABLE category (
  category_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name         VARCHAR(60) NOT NULL,
  CONSTRAINT uq_category_name UNIQUE (name)
) ENGINE=InnoDB;

CREATE TABLE question (
  question_id     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  organiser_id    INT UNSIGNED NOT NULL,
  category_id     INT UNSIGNED NULL,
  text            VARCHAR(500) NOT NULL,
  time_limit_sec  SMALLINT UNSIGNED NOT NULL DEFAULT 30,
  points          TINYINT UNSIGNED  NOT NULL DEFAULT 10,
  is_archived     BOOLEAN NOT NULL DEFAULT FALSE,
  created_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_question_organiser FOREIGN KEY (organiser_id) REFERENCES organiser(organiser_id) ON DELETE RESTRICT,
  CONSTRAINT fk_question_category  FOREIGN KEY (category_id)  REFERENCES category(category_id)  ON DELETE SET NULL,
  CONSTRAINT ck_question_time  CHECK (time_limit_sec BETWEEN 5 AND 300),
  CONSTRAINT ck_question_text  CHECK (CHAR_LENGTH(TRIM(text)) >= 5)
) ENGINE=InnoDB;

CREATE TABLE answer_option (
  option_id    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  question_id  INT UNSIGNED NOT NULL,
  text         VARCHAR(200) NOT NULL,
  is_correct   BOOLEAN NOT NULL DEFAULT FALSE,
  position     TINYINT UNSIGNED NOT NULL,
  CONSTRAINT fk_option_question FOREIGN KEY (question_id) REFERENCES question(question_id) ON DELETE CASCADE,
  CONSTRAINT uq_option_position UNIQUE (question_id, position),
  CONSTRAINT ck_option_position CHECK (position BETWEEN 1 AND 6)
) ENGINE=InnoDB;

CREATE TABLE event (
  event_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  organiser_id  INT UNSIGNED NOT NULL,
  title         VARCHAR(120) NOT NULL,
  venue         VARCHAR(120) NOT NULL,
  scheduled_at  DATETIME(3)  NOT NULL,
  status        ENUM('DRAFT','READY','DONE') NOT NULL DEFAULT 'DRAFT',
  created_at    DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_event_organiser FOREIGN KEY (organiser_id) REFERENCES organiser(organiser_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE event_question (
  event_id             INT UNSIGNED NOT NULL,
  question_id          INT UNSIGNED NOT NULL,
  position             SMALLINT UNSIGNED NOT NULL,
  time_limit_override  SMALLINT UNSIGNED NULL,
  PRIMARY KEY (event_id, question_id),
  CONSTRAINT uq_event_position UNIQUE (event_id, position),
  CONSTRAINT fk_eq_event    FOREIGN KEY (event_id)    REFERENCES event(event_id)       ON DELETE CASCADE,
  CONSTRAINT fk_eq_question FOREIGN KEY (question_id) REFERENCES question(question_id) ON DELETE RESTRICT,
  CONSTRAINT ck_eq_override CHECK (time_limit_override IS NULL OR time_limit_override BETWEEN 5 AND 300)
) ENGINE=InnoDB;

CREATE TABLE quiz_session (
  session_id          INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  event_id            INT UNSIGNED NOT NULL,
  code                CHAR(6) NOT NULL,
  status              ENUM('WAITING','IN_PROGRESS','COMPLETED') NOT NULL DEFAULT 'WAITING',
  phase               ENUM('NONE','OPEN','CLOSED') NOT NULL DEFAULT 'NONE',
  current_position    SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  question_opened_at  DATETIME(3) NULL,
  question_closes_at  DATETIME(3) NULL,
  is_locked           BOOLEAN NOT NULL DEFAULT FALSE,   -- no more joins
  version             INT UNSIGNED NOT NULL DEFAULT 1, -- bumped on every change, clients poll it
  created_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  started_at          DATETIME(3) NULL,
  finished_at         DATETIME(3) NULL,
  CONSTRAINT uq_session_code UNIQUE (code),
  CONSTRAINT fk_session_event FOREIGN KEY (event_id) REFERENCES event(event_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE participant (
  participant_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  session_id      INT UNSIGNED NOT NULL,
  pseudonym       VARCHAR(30) NOT NULL,
  team_name       VARCHAR(40) NULL,
  is_removed      BOOLEAN NOT NULL DEFAULT FALSE,
  final_score     INT UNSIGNED NULL,
  final_rank      SMALLINT UNSIGNED NULL,
  joined_at       DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT uq_participant_pseudonym UNIQUE (session_id, pseudonym),
  CONSTRAINT fk_participant_session FOREIGN KEY (session_id) REFERENCES quiz_session(session_id) ON DELETE CASCADE,
  CONSTRAINT ck_pseudonym CHECK (CHAR_LENGTH(TRIM(pseudonym)) BETWEEN 2 AND 30)
) ENGINE=InnoDB;

CREATE TABLE submission (
  submission_id   BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  session_id      INT UNSIGNED NOT NULL,
  participant_id  INT UNSIGNED NOT NULL,
  question_id     INT UNSIGNED NOT NULL,
  option_id       INT UNSIGNED NOT NULL,
  is_correct      BOOLEAN NOT NULL,
  points_awarded  SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  submitted_at    DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT uq_one_answer UNIQUE (participant_id, question_id),
  CONSTRAINT fk_sub_session     FOREIGN KEY (session_id)     REFERENCES quiz_session(session_id) ON DELETE CASCADE,
  CONSTRAINT fk_sub_participant FOREIGN KEY (participant_id) REFERENCES participant(participant_id) ON DELETE CASCADE,
  CONSTRAINT fk_sub_question    FOREIGN KEY (question_id)    REFERENCES question(question_id),
  CONSTRAINT fk_sub_option      FOREIGN KEY (option_id)      REFERENCES answer_option(option_id),
  INDEX ix_sub_session_question (session_id, question_id)
) ENGINE=InnoDB;

CREATE TABLE json_schema (
  name    VARCHAR(60) PRIMARY KEY,
  schema_json JSON NOT NULL
) ENGINE=InnoDB;

CREATE TABLE audit_log (
  audit_id     BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  occurred_at  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  actor_type   ENUM('organiser','participant','system') NOT NULL,
  actor_id     INT UNSIGNED NULL,
  action       VARCHAR(60) NOT NULL,
  entity       VARCHAR(40) NOT NULL,
  entity_id    INT UNSIGNED NULL,
  success      BOOLEAN NOT NULL DEFAULT TRUE,
  details      JSON NULL,
  INDEX ix_audit_entity (entity, entity_id),
  INDEX ix_audit_time (occurred_at)
) ENGINE=InnoDB;
```

### 5.3 Database users and access control

`database/schema/02_users_grants.sql`:

```sql
-- Owner: creates objects, used only by build.sh and migrations
CREATE USER IF NOT EXISTS 'pubquiz_owner'@'%' IDENTIFIED BY 'change-me-owner';
GRANT ALL PRIVILEGES ON pubquiz.* TO 'pubquiz_owner'@'%';

-- App: what both APIs use. EXECUTE only: no SELECT/INSERT on tables at all.
CREATE USER IF NOT EXISTS 'pubquiz_app'@'%' IDENTIFIED BY 'change-me-app';
GRANT EXECUTE ON pubquiz.* TO 'pubquiz_app'@'%';

-- Backup: read-only for mysqldump
CREATE USER IF NOT EXISTS 'pubquiz_backup'@'localhost' IDENTIFIED BY 'change-me-backup';
GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES, EVENT, PROCESS ON *.* TO 'pubquiz_backup'@'localhost';

FLUSH PRIVILEGES;
```

Every procedure is `SQL SECURITY DEFINER` with `DEFINER = 'pubquiz_owner'@'%'`, so the app user can run procedures but cannot read a single table directly. Even a fully compromised API cannot `SELECT * FROM organiser`. This is your strongest point in the security chapter.

### 5.4 The procedure contract (same for every procedure)

- **Signature:** `sp_<entity>_<action>(IN p_actor_id INT UNSIGNED, IN p_payload JSON)`. The API fills `p_actor_id` from the verified JWT, never from the request body.
- **Returns:** exactly one row, one column `response` (JSON):

```json
{ "ok": true,  "status": 201, "data": { "questionId": 42 } }
{ "ok": false, "status": 400, "error": { "code": "VALIDATION", "message": "timeLimitSec must be 5-300" } }
```

- The API copies `status` to the HTTP status and `data` / `error` to the body. Both APIs therefore return byte-identical responses, which is what makes them interchangeable.
- **Business errors** are raised with `SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '404|NOT_FOUND|Question not found'` (status|code|message).
- **Unexpected errors** become `500 INTERNAL` with a generic message; the real message goes only to `audit_log.details`.

Helpers, `database/procedures/000_helpers.sql`:

```sql
USE pubquiz;
DELIMITER $$

CREATE FUNCTION fn_ok(p_status SMALLINT, p_data JSON) RETURNS JSON
DETERMINISTIC NO SQL
RETURN JSON_OBJECT('ok', TRUE, 'status', p_status, 'data', p_data)$$

CREATE FUNCTION fn_error(p_sqlstate CHAR(5), p_msg TEXT) RETURNS JSON
DETERMINISTIC NO SQL
BEGIN
  IF p_sqlstate = '45000' AND p_msg LIKE '%|%|%' THEN
    RETURN JSON_OBJECT('ok', FALSE,
      'status', CAST(SUBSTRING_INDEX(p_msg, '|', 1) AS UNSIGNED),
      'error', JSON_OBJECT('code', SUBSTRING_INDEX(SUBSTRING_INDEX(p_msg, '|', 2), '|', -1),
                           'message', SUBSTRING_INDEX(p_msg, '|', -1)));
  ELSEIF p_sqlstate = '23000' THEN
    RETURN JSON_OBJECT('ok', FALSE, 'status', 409,
      'error', JSON_OBJECT('code', 'CONFLICT', 'message', 'Duplicate or conflicting data'));
  ELSEIF p_sqlstate = '22032' OR p_sqlstate = '22001' THEN
    RETURN JSON_OBJECT('ok', FALSE, 'status', 400,
      'error', JSON_OBJECT('code', 'VALIDATION', 'message', 'Invalid input format'));
  END IF;
  RETURN JSON_OBJECT('ok', FALSE, 'status', 500,
    'error', JSON_OBJECT('code', 'INTERNAL', 'message', 'Internal database error'));
END$$

CREATE PROCEDURE sp_audit_write(
  IN p_actor_type VARCHAR(20), IN p_actor_id INT UNSIGNED, IN p_action VARCHAR(60),
  IN p_entity VARCHAR(40), IN p_entity_id INT UNSIGNED, IN p_success BOOLEAN, IN p_details JSON)
SQL SECURITY DEFINER
BEGIN
  INSERT INTO audit_log(actor_type, actor_id, action, entity, entity_id, success, details)
  VALUES (p_actor_type, p_actor_id, p_action, p_entity, p_entity_id, p_success, p_details);
END$$

CREATE PROCEDURE sp_validate(IN p_schema_name VARCHAR(60), IN p_payload JSON)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_schema JSON;
  SELECT schema_json INTO v_schema FROM json_schema WHERE name = p_schema_name;
  IF p_payload IS NULL OR v_schema IS NULL OR NOT JSON_SCHEMA_VALID(v_schema, p_payload) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '400|VALIDATION|Payload does not match schema';
  END IF;
END$$

DELIMITER ;
```

JSON schemas live in a table, seeded by `database/schema/03_json_schemas.sql`:

```sql
INSERT INTO json_schema(name, schema_json) VALUES
('question.create', '{
  "type": "object",
  "required": ["text", "timeLimitSec", "options"],
  "additionalProperties": false,
  "properties": {
    "text":         { "type": "string", "minLength": 5, "maxLength": 500 },
    "categoryId":   { "type": "integer", "minimum": 1 },
    "timeLimitSec": { "type": "integer", "minimum": 5, "maximum": 300 },
    "points":       { "type": "integer", "minimum": 0, "maximum": 100 },
    "options": {
      "type": "array", "minItems": 2, "maxItems": 6,
      "items": {
        "type": "object", "required": ["text", "isCorrect"], "additionalProperties": false,
        "properties": {
          "text":      { "type": "string", "minLength": 1, "maxLength": 200 },
          "isCorrect": { "type": "boolean" }
        }
      }
    }
  }
}'),
('submission.create', '{
  "type": "object", "required": ["questionId", "optionId"], "additionalProperties": false,
  "properties": {
    "questionId": { "type": "integer", "minimum": 1 },
    "optionId":   { "type": "integer", "minimum": 1 }
  }
}'),
('participant.join', '{
  "type": "object", "required": ["code", "pseudonym"], "additionalProperties": false,
  "properties": {
    "code":      { "type": "string", "pattern": "^[A-HJ-NP-Z2-9]{6}$" },
    "pseudonym": { "type": "string", "minLength": 2, "maxLength": 30 },
    "teamName":  { "type": "string", "maxLength": 40 }
  }
}');
-- add one row per write procedure: organiser.register, event.create, event.update,
-- event.assignQuestion, event.reorder, question.update, category.create ...
```

### 5.5 Example procedure 1 — create a question (validation + transaction + audit)

```sql
DELIMITER $$
CREATE DEFINER = 'pubquiz_owner'@'%' PROCEDURE sp_question_create(
  IN p_actor_id INT UNSIGNED, IN p_payload JSON)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_state CHAR(5) DEFAULT '00000';
  DECLARE v_msg TEXT;
  DECLARE v_qid INT UNSIGNED;
  DECLARE v_correct INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    GET DIAGNOSTICS CONDITION 1 v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
    ROLLBACK;
    CALL sp_audit_write('organiser', p_actor_id, 'QUESTION_CREATE', 'question', NULL, FALSE,
                        JSON_OBJECT('sqlstate', v_state, 'message', v_msg));
    SELECT fn_error(v_state, v_msg) AS response;
  END;

  CALL sp_validate('question.create', p_payload);

  -- business rule the schema cannot express: exactly one correct option
  SELECT COUNT(*) INTO v_correct
  FROM JSON_TABLE(p_payload, '$.options[*]' COLUMNS (is_correct BOOLEAN PATH '$.isCorrect')) o
  WHERE o.is_correct;
  IF v_correct <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '400|VALIDATION|Exactly one option must be correct';
  END IF;

  START TRANSACTION;
    INSERT INTO question(organiser_id, category_id, text, time_limit_sec, points)
    VALUES (p_actor_id,
            JSON_VALUE(p_payload, '$.categoryId' RETURNING UNSIGNED),
            TRIM(JSON_VALUE(p_payload, '$.text' RETURNING CHAR(500))),
            JSON_VALUE(p_payload, '$.timeLimitSec' RETURNING UNSIGNED),
            COALESCE(JSON_VALUE(p_payload, '$.points' RETURNING UNSIGNED), 10));
    SET v_qid = LAST_INSERT_ID();

    INSERT INTO answer_option(question_id, text, is_correct, position)
    SELECT v_qid, TRIM(o.text), o.is_correct, o.pos
    FROM JSON_TABLE(p_payload, '$.options[*]' COLUMNS (
           pos        FOR ORDINALITY,
           text       VARCHAR(200) PATH '$.text',
           is_correct BOOLEAN      PATH '$.isCorrect')) o;

    CALL sp_audit_write('organiser', p_actor_id, 'QUESTION_CREATE', 'question', v_qid, TRUE, NULL);
  COMMIT;

  SELECT fn_ok(201, JSON_OBJECT('questionId', v_qid)) AS response;
END$$
DELIMITER ;
```

(MariaDB note: drop the `RETURNING ...` parts of `JSON_VALUE` and wrap with `CAST(... AS UNSIGNED)`.)

### 5.6 Example procedure 2 — submit an answer (server-side timer)

```sql
DELIMITER $$
CREATE DEFINER = 'pubquiz_owner'@'%' PROCEDURE sp_submission_create(
  IN p_participant_id INT UNSIGNED, IN p_payload JSON)
SQL SECURITY DEFINER
BEGIN
  DECLARE v_state CHAR(5); DECLARE v_msg TEXT;
  DECLARE v_session INT UNSIGNED; DECLARE v_removed BOOLEAN;
  DECLARE v_status VARCHAR(20); DECLARE v_phase VARCHAR(10);
  DECLARE v_closes DATETIME(3); DECLARE v_current_q INT UNSIGNED;
  DECLARE v_qid INT UNSIGNED; DECLARE v_oid INT UNSIGNED;
  DECLARE v_correct BOOLEAN; DECLARE v_points SMALLINT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    GET DIAGNOSTICS CONDITION 1 v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
    ROLLBACK;
    CALL sp_audit_write('participant', p_participant_id, 'SUBMISSION_CREATE', 'submission', NULL, FALSE,
                        JSON_OBJECT('sqlstate', v_state, 'message', v_msg));
    SELECT fn_error(v_state, v_msg) AS response;
  END;

  CALL sp_validate('submission.create', p_payload);
  SET v_qid = JSON_VALUE(p_payload, '$.questionId' RETURNING UNSIGNED);
  SET v_oid = JSON_VALUE(p_payload, '$.optionId'   RETURNING UNSIGNED);

  SELECT p.session_id, p.is_removed, s.status, s.phase, s.question_closes_at, eq.question_id
    INTO v_session, v_removed, v_status, v_phase, v_closes, v_current_q
  FROM participant p
  JOIN quiz_session s ON s.session_id = p.session_id
  LEFT JOIN event_question eq ON eq.event_id = s.event_id AND eq.position = s.current_position
  WHERE p.participant_id = p_participant_id;

  IF v_session IS NULL OR v_removed THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '403|FORBIDDEN|Not an active participant';
  END IF;
  IF v_status <> 'IN_PROGRESS' OR v_phase <> 'OPEN' OR v_current_q <> v_qid THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '409|NOT_OPEN|This question is not open';
  END IF;
  IF NOW(3) > v_closes THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '409|TIME_UP|Time is up';
  END IF;

  SELECT o.is_correct, IF(o.is_correct, q.points, 0) INTO v_correct, v_points
  FROM answer_option o JOIN question q ON q.question_id = o.question_id
  WHERE o.option_id = v_oid AND o.question_id = v_qid;
  IF v_correct IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '400|VALIDATION|Option does not belong to question';
  END IF;

  START TRANSACTION;
    INSERT INTO submission(session_id, participant_id, question_id, option_id, is_correct, points_awarded)
    VALUES (v_session, p_participant_id, v_qid, v_oid, v_correct, v_points);  -- 2nd answer -> 23000 -> 409
    CALL sp_audit_write('participant', p_participant_id, 'SUBMISSION_CREATE', 'submission', LAST_INSERT_ID(), TRUE, NULL);
  COMMIT;

  -- do not reveal correctness until the question closes
  SELECT fn_ok(201, JSON_OBJECT('accepted', TRUE, 'submittedAt', DATE_FORMAT(NOW(3), '%Y-%m-%dT%H:%i:%s.%fZ'))) AS response;
END$$
DELIMITER ;
```

### 5.7 Session flow procedures (the quiz engine)

| Procedure | Rule it enforces |
| --- | --- |
| `sp_session_create(organiser, {eventId})` | Event must belong to organiser and have ≥ 1 question. Generates a unique 6-char code from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (loop until no clash). Status `WAITING`. |
| `sp_participant_join(NULL, {code, pseudonym, teamName?})` | Session exists, `WAITING`, not locked, pseudonym unique in session. Returns `participantId`, `sessionId` (API then signs a participant JWT). |
| `sp_session_lock(organiser, {sessionId, locked})` | Optional feature: stop new joins. |
| `sp_participant_remove(organiser, {participantId})` | Sets `is_removed`; their submissions stop counting. |
| `sp_session_begin(organiser, {sessionId})` | `WAITING` → `IN_PROGRESS`, then opens question 1 (same logic as next). |
| `sp_session_next(organiser, {sessionId})` | Only when phase is `NONE` or `CLOSED`. Moves `current_position + 1`, sets `question_opened_at = NOW(3)`, `question_closes_at = NOW(3) + COALESCE(override, time_limit_sec) SECOND`, phase `OPEN`, `version + 1`. Error `409 NO_MORE_QUESTIONS` at the end. |
| `sp_session_state(actor, {code})` | **Lazy close:** if phase `OPEN` and `NOW(3) > closes_at`, set phase `CLOSED`, `version + 1`. Returns status, phase, version, `serverTime`, current question + options (no `isCorrect` while open), `closesAt`, participant count, `isLast`. |
| `sp_session_question_stats(organiser, {sessionId})` | Per option: count of answers; correct/incorrect counts; who answered. Only after close for participants. |
| `sp_session_leaderboard(actor, {sessionId})` | `SUM(points_awarded)` per non-removed participant, `RANK() OVER (ORDER BY score DESC)`, tie-break by total answer time. |
| `sp_session_finish(organiser, {sessionId})` | Only after the last question is closed. In one transaction: writes `final_score` and `final_rank` to every participant, status `COMPLETED`, `finished_at`, event status `DONE`. |

The other CRUD procedures follow the same template as 5.5: `sp_organiser_register`, `sp_organiser_get_for_login` (returns the hash; bcrypt check happens in the API), `sp_category_list/create`, `sp_question_get/list/update/archive`, `sp_event_create/get/list/update/delete`, `sp_event_question_assign/remove/reorder`, `sp_audit_list`. Rules worth coding: only the owner organiser may read/update their events and questions (`403`), a question used in a completed session is archived not deleted, an event cannot be edited while a session of it is `IN_PROGRESS`.

### 5.8 Build script

`database/build.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
DB_HOST=${DB_HOST:-127.0.0.1}; DB_USER=${DB_USER:-root}; DB_PASS=${DB_PASS:-root}
run() { mysql -h "$DB_HOST" -u "$DB_USER" -p"$DB_PASS" --default-character-set=utf8mb4 "$@"; }

run < schema/01_schema.sql
run < schema/02_users_grants.sql
run pubquiz < schema/03_json_schemas.sql
for f in procedures/*.sql; do echo "-> $f"; run pubquiz < "$f"; done
[ "${SEED:-1}" = "1" ] && run pubquiz < seed/01_demo.sql
echo "Database built."
```

Name procedure files with numeric prefixes (`000_helpers.sql`, `010_organiser.sql`, `020_category.sql`, `030_question.sql`, `040_event.sql`, `050_session.sql`, `060_participant.sql`, `070_submission.sql`, `090_audit.sql`) so the loop runs them in dependency order. Every file starts with `DROP PROCEDURE IF EXISTS ...` so it is re-runnable.

### 5.9 Audit trail

- Every write procedure logs success **and** failure through `sp_audit_write` (who, what, which row, when, outcome, technical details).
- Failed logins are logged by `sp_organiser_get_for_login` being called with a flag from the API (`{"email":..., "result":"FAIL"}` via `sp_audit_login`), so brute-force attempts are visible.
- `audit_log` has no FK, so rows survive deletes. The app user cannot `UPDATE`/`DELETE` it (EXECUTE-only grant), so logs are tamper-resistant from the API side.
- Optional extra: `AFTER UPDATE`/`AFTER DELETE` triggers on `question` and `event` that store `JSON_OBJECT('before', ..., 'after', ...)` for a full change history.
- Retention: a MySQL `EVENT` that deletes audit rows older than 365 days (write this in the docs as the policy).

### 5.10 Backup and recovery

`database/backup/backup.sh` (cron on the server, daily 03:00):

```bash
#!/usr/bin/env bash
set -euo pipefail
STAMP=$(date +%F_%H%M)
DEST=/var/backups/pubquiz
mkdir -p "$DEST"
docker exec pubquiz-db mysqldump -u pubquiz_backup -p"$BACKUP_PASS" \
  --single-transaction --routines --triggers --events --set-gtid-purged=OFF pubquiz \
  | gzip > "$DEST/pubquiz_$STAMP.sql.gz"
find "$DEST" -name 'pubquiz_*.sql.gz' -mtime +14 -delete
```

`crontab -e` → `0 3 * * * BACKUP_PASS=... /home/<you>/pubquiz/database/backup/backup.sh >> /var/log/pubquiz-backup.log 2>&1`

`restore.sh`: `gunzip -c pubquiz_<stamp>.sql.gz | docker exec -i pubquiz-db mysql -u root -p pubquiz`. In the docs, state RPO = 24 h (max data lost), RTO = 15 min (time to restore), monthly restore test into a scratch database, and an off-server copy (`scp` or `rclone` to OneDrive weekly).

### 5.11 Test scripts (BASDO3 Part 3)

Tiny assertion framework, `database/tests/000_framework.sql`:

```sql
CREATE TABLE IF NOT EXISTS test_result (
  id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(200), passed BOOLEAN, detail JSON,
  run_at DATETIME(3) DEFAULT CURRENT_TIMESTAMP(3));

DELIMITER $$
CREATE PROCEDURE t_expect_status(IN p_name VARCHAR(200), IN p_response JSON, IN p_status INT)
BEGIN
  INSERT INTO test_result(name, passed, detail)
  VALUES (p_name, JSON_VALUE(p_response, '$.status' RETURNING SIGNED) = p_status, p_response);
END$$
DELIMITER ;
```

Because procedures return a result set (not an OUT param), each test captures it with a wrapper: add an optional OUT variant, or simpler, make every procedure also set the session variable `@last_response` before its final `SELECT`. Then a test reads:

```sql
-- 030_question_tests.sql
CALL sp_question_create(1, '{"text":"Capital of Luxembourg?","timeLimitSec":20,
  "options":[{"text":"Luxembourg","isCorrect":true},{"text":"Esch","isCorrect":false}]}');
CALL t_expect_status('question: valid create returns 201', @last_response, 201);

CALL sp_question_create(1, '{"text":"Hi","timeLimitSec":20,"options":[]}');
CALL t_expect_status('question: too short + no options returns 400', @last_response, 400);

CALL sp_question_create(1, '{"text":"Two correct?","timeLimitSec":20,
  "options":[{"text":"A","isCorrect":true},{"text":"B","isCorrect":true}]}');
CALL t_expect_status('question: two correct options returns 400', @last_response, 400);

CALL sp_question_create(1, '{"text":"x\'; DROP TABLE question; --","timeLimitSec":20,
  "options":[{"text":"A","isCorrect":true},{"text":"B","isCorrect":false}]}');
CALL t_expect_status('security: SQL injection text is stored as plain text', @last_response, 201);

CALL sp_question_create(1, '{"text":"Extra field","timeLimitSec":20,"admin":true,
  "options":[{"text":"A","isCorrect":true},{"text":"B","isCorrect":false}]}');
CALL t_expect_status('security: unknown properties rejected by JSON schema', @last_response, 400);
```

Scenario checklist to cover (one file per area):

- [ ] Valid create/read/update/delete for every entity
- [ ] Each JSON schema rule broken once (missing field, wrong type, too long, extra property, malformed JSON)
- [ ] Ownership: organiser 2 cannot read/update organiser 1's event (`403`)
- [ ] Duplicate email on register, duplicate pseudonym in a session (`409`)
- [ ] Join a locked / started / unknown session
- [ ] Answer after time is up (use a 5 s question and `DO SLEEP(6)`), answer twice, answer a non-current question
- [ ] `next` while a question is open, `finish` before the last question
- [ ] Transaction rollback: a question whose 3rd option is invalid leaves **no** question row behind
- [ ] Audit: after each failing test, the matching `audit_log` row exists with `success = 0`
- [ ] Grants: connect as `pubquiz_app` and prove `SELECT * FROM organiser` fails with error 1142

`database/tests/run_tests.sh` runs every file, then prints `SELECT name, passed FROM test_result` and exits with code 1 if any row has `passed = 0` (that makes `db.yml` go red).

## 6. OpenAPI 3 specification and public docs (FUWEB)

Write `api-spec/openapi.yaml` (OAS 3.0.3: allowed by the brief's "3.\*.\*" and the version every validator, mock server and code generator supports fully) **before** any API code. It is graded on its own, it is the contract both APIs are tested against, and the web client types are generated from it.

### 6.1 Endpoint list

All paths are under `/api/v1`. Lock = bearer JWT required (`O` organiser, `P` participant).

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/health` | — | Liveness check for CI and Docker |
| POST | `/auth/register` | — | Create organiser, returns token |
| POST | `/auth/login` | — | Email + password, returns token |
| GET | `/auth/me` | O | Current organiser |
| GET, POST | `/categories` | O | List / create categories |
| GET, POST | `/questions` | O | List (filter `?categoryId=&search=&page=&size=`) / create |
| GET, PUT, DELETE | `/questions/{questionId}` | O | Read / update / archive |
| GET, POST | `/events` | O | List my events / create |
| GET, PUT, DELETE | `/events/{eventId}` | O | Event details incl. ordered questions / update / delete |
| POST | `/events/{eventId}/questions` | O | Assign question `{questionId, position?, timeLimitOverride?}` |
| DELETE | `/events/{eventId}/questions/{questionId}` | O | Unassign |
| PUT | `/events/{eventId}/questions/order` | O | Reorder `{questionIds: [..]}` |
| GET | `/events/{eventId}/results` | O | Past sessions with final leaderboards |
| POST | `/events/{eventId}/sessions` | O | **Start Quiz**: create session, returns `code` + `joinUrl` |
| POST | `/sessions/{code}/join` | — | Guest join `{pseudonym, teamName?}`, returns participant token |
| GET | `/sessions/{code}/state` | O or P | Polled every second (see 2.3) |
| GET | `/sessions/{code}/participants` | O | Waiting-room list |
| DELETE | `/sessions/{code}/participants/{participantId}` | O | Remove participant (optional feature) |
| PATCH | `/sessions/{code}/lock` | O | `{locked: true}` blocks new joins (optional) |
| POST | `/sessions/{code}/begin` | O | **Begin Quiz** |
| POST | `/sessions/{code}/next` | O | **Next Question** |
| POST | `/sessions/{code}/finish` | O | **Finish Quiz** |
| POST | `/sessions/{code}/answers` | P | Submit `{questionId, optionId}` |
| GET | `/sessions/{code}/stats` | O (P after close) | Answer stats for current question |
| GET | `/sessions/{code}/leaderboard` | O or P | Live / final leaderboard |

### 6.2 Skeleton of `openapi.yaml`

```yaml
openapi: 3.0.3
info:
  title: PubQuiz API
  version: 1.0.0
  description: |
    API for organising and playing pub quizzes. Implemented twice (Node.js / Spring Boot)
    with identical behaviour. All times are UTC ISO-8601.
  contact: { name: Joey, url: https://github.com/<you>/pubquiz }
servers:
  - url: https://<your-server>/api/v1
    description: School server
  - url: http://localhost:8080/api/v1
    description: Local
tags:
  - { name: Auth }
  - { name: Questions }
  - { name: Events }
  - { name: Sessions }
  - { name: Play }
security:
  - bearerAuth: []
paths:
  /auth/login:
    post:
      tags: [Auth]
      summary: Log in as organiser
      security: []
      requestBody:
        required: true
        content:
          application/json:
            schema: { $ref: '#/components/schemas/LoginRequest' }
            example: { email: quizmaster@example.com, password: Secret123! }
      responses:
        '200':
          description: Logged in
          content:
            application/json:
              schema: { $ref: '#/components/schemas/TokenResponse' }
        '400': { $ref: '#/components/responses/ValidationError' }
        '401': { $ref: '#/components/responses/Unauthorized' }
  /sessions/{code}/answers:
    post:
      tags: [Play]
      summary: Submit an answer for the open question
      parameters:
        - $ref: '#/components/parameters/SessionCode'
      requestBody:
        required: true
        content:
          application/json:
            schema: { $ref: '#/components/schemas/AnswerRequest' }
      responses:
        '201':
          description: Answer accepted (correctness revealed after close)
          content:
            application/json:
              schema: { $ref: '#/components/schemas/AnswerAccepted' }
        '409':
          description: Question not open, time is up, or already answered
          content:
            application/json:
              schema: { $ref: '#/components/schemas/Error' }
components:
  securitySchemes:
    bearerAuth: { type: http, scheme: bearer, bearerFormat: JWT }
  parameters:
    SessionCode:
      name: code
      in: path
      required: true
      schema: { type: string, pattern: '^[A-HJ-NP-Z2-9]{6}$' }
  schemas:
    LoginRequest:
      type: object
      required: [email, password]
      additionalProperties: false
      properties:
        email: { type: string, format: email, maxLength: 254 }
        password: { type: string, minLength: 8, maxLength: 72 }
    TokenResponse:
      type: object
      required: [token, expiresAt, role]
      properties:
        token: { type: string }
        expiresAt: { type: string, format: date-time }
        role: { type: string, enum: [organiser, participant] }
    AnswerRequest:
      type: object
      required: [questionId, optionId]
      additionalProperties: false
      properties:
        questionId: { type: integer, minimum: 1 }
        optionId: { type: integer, minimum: 1 }
    AnswerAccepted:
      type: object
      properties:
        accepted: { type: boolean }
        submittedAt: { type: string, format: date-time }
    SessionState:
      type: object
      required: [code, status, phase, version, serverTime]
      properties:
        code: { type: string }
        status: { type: string, enum: [WAITING, IN_PROGRESS, COMPLETED] }
        phase: { type: string, enum: [NONE, OPEN, CLOSED] }
        version: { type: integer }
        serverTime: { type: string, format: date-time }
        position: { type: integer }
        totalQuestions: { type: integer }
        isLast: { type: boolean }
        participantCount: { type: integer }
        question: { $ref: '#/components/schemas/PublicQuestion' }
        openedAt: { type: string, format: date-time }
        closesAt: { type: string, format: date-time }
    Error:
      type: object
      required: [code, message]
      properties:
        code: { type: string, example: VALIDATION }
        message: { type: string }
        details: { type: array, items: { type: object } }
  responses:
    ValidationError:
      description: Invalid input
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    Unauthorized:
      description: Missing or invalid token
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
```

Rules for a good grade: every operation has `summary`, `operationId` (e.g. `submitAnswer`), request and response **examples**, every error status it can return, and `additionalProperties: false` on request bodies. Split into files once it grows (`paths/*.yaml`, `schemas/*.yaml`) and bundle with `npx @redocly/cli bundle`.

### 6.3 `redocly.yaml`

```yaml
extends:
  - recommended
rules:
  operation-operationId: error
  operation-4xx-response: error
  no-unused-components: warn
  security-defined: error
```

### 6.4 Swagger UI page, `api-spec/swagger.html`

```html
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <title>PubQuiz API – Swagger UI</title>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/swagger-ui-dist@5/swagger-ui.css" />
</head>
<body>
  <div id="swagger"></div>
  <script src="https://cdn.jsdelivr.net/npm/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
  <script>
    SwaggerUIBundle({ url: '../openapi.yaml', dom_id: '#swagger' });
  </script>
</body>
</html>
```

The `docs.yml` workflow (4.9) publishes it. If your repo is private, create a second public repo `pubquiz-docs`, and in `docs.yml` push the `site/` folder there with `peaceiris/actions-gh-pages` and a deploy key.

### 6.5 Mock server while the real API is not ready

`npx @stoplight/prism-cli mock api-spec/openapi.yaml -p 4010` serves fake responses from your examples. Start the web and mobile UIs against `http://localhost:4010` so frontend work is never blocked by backend work.

## 7. Node.js API (FUWEB)

The Node API is a thin translator: verify JWT, validate against `openapi.yaml`, call one stored procedure, copy its `status` and `data` to the HTTP response. Business logic stays in SQL.

### 7.1 Scaffold

```bash
cd api-node
npm init -y
npm i express@5 mysql2 jsonwebtoken bcrypt express-openapi-validator helmet cors express-rate-limit pino-http dotenv
npm i -D vitest supertest eslint @eslint/js globals prettier nodemon
mkdir -p src/{routes,middleware,lib} test
```

`package.json` (relevant parts):

```json
{
  "name": "pubquiz-api-node",
  "type": "module",
  "engines": { "node": ">=22" },
  "scripts": {
    "dev": "nodemon src/server.js",
    "start": "node src/server.js",
    "lint": "eslint .",
    "test": "vitest run"
  }
}
```

Folder layout:

```text
api-node/
├── src/
│   ├── server.js          # listen()
│   ├── app.js             # express app (exported for tests)
│   ├── config.js          # env vars, fail fast if missing
│   ├── lib/db.js          # pool + callProc()
│   ├── lib/jwt.js         # sign / verify
│   ├── middleware/auth.js # requireRole('organiser' | 'participant')
│   ├── middleware/errors.js
│   └── routes/{auth,categories,questions,events,sessions}.js
├── test/
├── Dockerfile
└── .env.example
```

### 7.2 `.env.example`

```ini
PORT=8080
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=pubquiz_app
DB_PASS=change-me-app
DB_NAME=pubquiz
JWT_SECRET=replace-with-64-random-hex-chars
JWT_TTL_ORGANISER=8h
JWT_TTL_PARTICIPANT=4h
CORS_ORIGINS=http://localhost:5173,https://<your-server>
OPENAPI_PATH=../api-spec/openapi.yaml
```

### 7.3 `src/lib/db.js` — one function for every procedure

```js
import mysql from 'mysql2/promise';
import { config } from '../config.js';

export const pool = mysql.createPool({
  host: config.db.host, port: config.db.port,
  user: config.db.user, password: config.db.pass, database: config.db.name,
  connectionLimit: 10, timezone: 'Z', dateStrings: false,
});

/** Calls sp_<name>(actorId, payloadJson) and returns { ok, status, data | error } */
export async function callProc(name, actorId, payload = {}) {
  if (!/^sp_[a-z_]+$/.test(name)) throw new Error('Invalid procedure name');
  const [results] = await pool.query(`CALL ${name}(?, ?)`, [actorId ?? null, JSON.stringify(payload)]);
  const row = results[0]?.[0];
  if (!row) throw new Error(`Procedure ${name} returned nothing`);
  return typeof row.response === 'string' ? JSON.parse(row.response) : row.response;
}
```

The `?` placeholders are parameterized; the procedure name is whitelisted by regex and never comes from the user. That is your SQL-injection story on the API side.

### 7.4 `src/lib/jwt.js` and `src/middleware/auth.js`

```js
// jwt.js
import jwt from 'jsonwebtoken';
import { config } from '../config.js';
const OPTS = { algorithm: 'HS256', issuer: 'pubquiz' };

export function signOrganiser(id) {
  return jwt.sign({ sub: String(id), role: 'organiser' }, config.jwt.secret,
    { ...OPTS, expiresIn: config.jwt.ttlOrganiser });
}
export function signParticipant(participantId, sessionCode) {
  return jwt.sign({ sub: String(participantId), role: 'participant', session: sessionCode },
    config.jwt.secret, { ...OPTS, expiresIn: config.jwt.ttlParticipant });
}
export const verify = (token) => jwt.verify(token, config.jwt.secret, { algorithms: ['HS256'], issuer: 'pubquiz' });
```

```js
// middleware/auth.js
import { verify } from '../lib/jwt.js';

export const requireRole = (...roles) => (req, res, next) => {
  const header = req.get('authorization') ?? '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Missing token' });
  try {
    const claims = verify(token);
    if (!roles.includes(claims.role)) return res.status(403).json({ code: 'FORBIDDEN', message: 'Wrong role' });
    if (claims.role === 'participant' && req.params.code && claims.session !== req.params.code)
      return res.status(403).json({ code: 'FORBIDDEN', message: 'Token is for another session' });
    req.user = { id: Number(claims.sub), role: claims.role, session: claims.session };
    next();
  } catch {
    res.status(401).json({ code: 'UNAUTHORIZED', message: 'Invalid or expired token' });
  }
};
```

The Spring API must produce **exactly these claims** (`sub` as string, `role`, `session`, `iss: pubquiz`, HS256) so tokens work on both.

### 7.5 `src/app.js`

```js
import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import pinoHttp from 'pino-http';
import * as OpenApiValidator from 'express-openapi-validator';
import { config } from './config.js';
import auth from './routes/auth.js';
import questions from './routes/questions.js';
import events from './routes/events.js';
import sessions from './routes/sessions.js';
import categories from './routes/categories.js';
import { errorHandler } from './middleware/errors.js';

export const app = express();
app.use(helmet());
app.use(cors({ origin: config.corsOrigins, allowedHeaders: ['Authorization', 'Content-Type'] }));
app.use(express.json({ limit: '100kb' }));
app.use(pinoHttp());

app.get('/api/v1/health', (req, res) => res.json({ status: 'ok' }));

app.use(OpenApiValidator.middleware({
  apiSpec: config.openapiPath,
  validateRequests: true,
  validateResponses: process.env.NODE_ENV !== 'production', // catch contract drift in dev/CI
  ignoreUndocumented: false,
}));

app.use('/api/v1/auth', auth);
app.use('/api/v1/categories', categories);
app.use('/api/v1/questions', questions);
app.use('/api/v1/events', events);
app.use('/api/v1/sessions', sessions);
app.use(errorHandler);
```

### 7.6 A route file — the pattern you repeat

```js
// routes/sessions.js
import { Router } from 'express';
import { callProc } from '../lib/db.js';
import { requireRole } from '../middleware/auth.js';
import { signParticipant } from '../lib/jwt.js';

const r = Router();
const send = (res, out) => out.ok ? res.status(out.status).json(out.data) : res.status(out.status).json(out.error);

r.post('/:code/join', async (req, res, next) => {
  try {
    const out = await callProc('sp_participant_join', null, { code: req.params.code, ...req.body });
    if (!out.ok) return send(res, out);
    const token = signParticipant(out.data.participantId, req.params.code);
    res.status(201).json({ ...out.data, token, role: 'participant' });
  } catch (e) { next(e); }
});

r.get('/:code/state', requireRole('organiser', 'participant'), async (req, res, next) => {
  try { send(res, await callProc('sp_session_state', req.user.id, { code: req.params.code, role: req.user.role })); }
  catch (e) { next(e); }
});

for (const action of ['begin', 'next', 'finish']) {
  r.post(`/:code/${action}`, requireRole('organiser'), async (req, res, next) => {
    try { send(res, await callProc(`sp_session_${action}`, req.user.id, { code: req.params.code })); }
    catch (e) { next(e); }
  });
}

r.post('/:code/answers', requireRole('participant'), async (req, res, next) => {
  try { send(res, await callProc('sp_submission_create', req.user.id, req.body)); }
  catch (e) { next(e); }
});

export default r;
```

Login (`routes/auth.js`): call `sp_organiser_get_for_login({email})`, `bcrypt.compare(password, hash)`, on failure call `sp_audit_login` with `FAIL` and answer **401 with the same message for unknown email and wrong password** (no user enumeration). Register: `bcrypt.hash(password, 12)` then `sp_organiser_register({email, displayName, passwordHash})`. Put `express-rate-limit` (10 requests / 15 min / IP) on both.

### 7.7 `src/middleware/errors.js`

```js
export function errorHandler(err, req, res, _next) {
  if (err.status && err.errors) { // from express-openapi-validator
    return res.status(err.status).json({ code: 'VALIDATION', message: err.message, details: err.errors });
  }
  req.log?.error(err);
  res.status(500).json({ code: 'INTERNAL', message: 'Unexpected server error' });
}
```

### 7.8 Tests

- `test/auth.test.js`: register → login → `/auth/me`; wrong password 401; missing field 400.
- `test/flow.test.js`: full quiz with supertest: organiser creates 2 questions + event, starts session, 2 participants join, begin, both answer, next, finish, leaderboard has ranks 1 and 2.
- Run against the CI MySQL (4.3). Locally: `docker compose -f deploy/docker-compose.yml up -d db` then `npm test`.

### 7.9 `Dockerfile` (build context = repo root, so the spec is copied in)

```dockerfile
FROM node:22-alpine
WORKDIR /app
COPY api-node/package*.json ./
RUN npm ci --omit=dev
COPY api-node/src ./src
COPY api-spec/openapi.yaml ./openapi.yaml
ENV NODE_ENV=production PORT=8080 OPENAPI_PATH=/app/openapi.yaml
USER node
EXPOSE 8080
HEALTHCHECK CMD wget -qO- http://localhost:8080/api/v1/health || exit 1
CMD ["node", "src/server.js"]
```

## 8. Spring Boot API (JAVA3)

Same contract, same database, same procedures, same JWT secret: the Spring API is a second translator, so most of the effort is matching the Node API's exact HTTP behaviour.

### 8.1 Generate the project

On [start.spring.io](https://start.spring.io): Maven, Java 21, Spring Boot 3.x (latest stable), Group `lu.pubquiz`, Artifact `api`, Packaging Jar. Dependencies: **Spring Web, Spring Security, JDBC API, MySQL Driver, Validation, Spring Boot DevTools**. Unzip into `api-spring/`.

Add to `pom.xml`:

```xml
<dependency>
  <groupId>io.jsonwebtoken</groupId><artifactId>jjwt-api</artifactId><version>0.12.6</version>
</dependency>
<dependency>
  <groupId>io.jsonwebtoken</groupId><artifactId>jjwt-impl</artifactId><version>0.12.6</version><scope>runtime</scope>
</dependency>
<dependency>
  <groupId>io.jsonwebtoken</groupId><artifactId>jjwt-jackson</artifactId><version>0.12.6</version><scope>runtime</scope>
</dependency>
<dependency>
  <groupId>org.springframework.security</groupId><artifactId>spring-security-crypto</artifactId>
</dependency>
```

Package layout:

```text
lu.pubquiz.api
├── ApiApplication.java
├── config/      SecurityConfig, CorsConfig
├── security/    JwtService, JwtFilter, JsonAuthEntryPoint, JsonAccessDenied
├── db/          ProcClient
└── web/         HealthController, AuthController, QuestionController,
                 EventController, SessionController, GlobalExceptionHandler
```

### 8.2 `application.yml`

```yaml
server:
  port: 8080
  servlet:
    context-path: /api/v1
spring:
  datasource:
    url: jdbc:mysql://${DB_HOST:localhost}:${DB_PORT:3306}/${DB_NAME:pubquiz}?connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true
    username: ${DB_USER:pubquiz_app}
    password: ${DB_PASS:change-me-app}
  jackson:
    default-property-inclusion: non_null
pubquiz:
  jwt:
    secret: ${JWT_SECRET}
    ttl-organiser: PT8H
    ttl-participant: PT4H
  cors-origins: ${CORS_ORIGINS:http://localhost:5173}
```

### 8.3 `ProcClient` — the Java twin of `callProc`

```java
@Component
public class ProcClient {
    private static final Pattern NAME = Pattern.compile("^sp_[a-z_]+$");
    private final JdbcTemplate jdbc;
    private final ObjectMapper json;

    public ProcClient(JdbcTemplate jdbc, ObjectMapper json) { this.jdbc = jdbc; this.json = json; }

    public ResponseEntity<JsonNode> call(String proc, Integer actorId, Object payload) {
        if (!NAME.matcher(proc).matches()) throw new IllegalArgumentException("bad proc");
        try {
            String raw = jdbc.queryForObject("CALL " + proc + "(?, ?)", String.class,
                    actorId, json.writeValueAsString(payload));
            JsonNode out = json.readTree(raw);
            int status = out.get("status").asInt();
            JsonNode body = out.get("ok").asBoolean() ? out.get("data") : out.get("error");
            return ResponseEntity.status(status).body(body);
        } catch (JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
    }
}
```

### 8.4 JWT (must match Node byte for byte in meaning)

```java
@Service
public class JwtService {
    private final SecretKey key;
    private final Duration ttlOrganiser, ttlParticipant;

    public JwtService(@Value("${pubquiz.jwt.secret}") String secret,
                      @Value("${pubquiz.jwt.ttl-organiser}") Duration o,
                      @Value("${pubquiz.jwt.ttl-participant}") Duration p) {
        this.key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8)); // secret >= 32 bytes
        this.ttlOrganiser = o; this.ttlParticipant = p;
    }

    public String organiser(int id) {
        return Jwts.builder().issuer("pubquiz").subject(String.valueOf(id))
            .claim("role", "organiser")
            .issuedAt(new Date()).expiration(Date.from(Instant.now().plus(ttlOrganiser)))
            .signWith(key, Jwts.SIG.HS256).compact();
    }

    public String participant(int id, String sessionCode) {
        return Jwts.builder().issuer("pubquiz").subject(String.valueOf(id))
            .claim("role", "participant").claim("session", sessionCode)
            .issuedAt(new Date()).expiration(Date.from(Instant.now().plus(ttlParticipant)))
            .signWith(key, Jwts.SIG.HS256).compact();
    }

    public Claims parse(String token) {
        return Jwts.parser().verifyWith(key).requireIssuer("pubquiz").build()
            .parseSignedClaims(token).getPayload();
    }
}
```

`JwtFilter extends OncePerRequestFilter`: read `Authorization: Bearer ...`, `parse()`, put a `UsernamePasswordAuthenticationToken(principal, null, List.of(new SimpleGrantedAuthority("ROLE_" + role.toUpperCase())))` in the `SecurityContextHolder`. The principal is a small record `AuthUser(int id, String role, String session)`.

### 8.5 `SecurityConfig`

```java
@Bean
SecurityFilterChain chain(HttpSecurity http, JwtFilter jwt,
                          JsonAuthEntryPoint entry, JsonAccessDenied denied) throws Exception {
    return http
        .csrf(c -> c.disable())
        .cors(Customizer.withDefaults())
        .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
        .authorizeHttpRequests(a -> a
            .requestMatchers("/health", "/auth/register", "/auth/login").permitAll()
            .requestMatchers(HttpMethod.POST, "/sessions/*/join").permitAll()
            .requestMatchers(HttpMethod.POST, "/sessions/*/answers").hasRole("PARTICIPANT")
            .requestMatchers(HttpMethod.GET, "/sessions/*/state", "/sessions/*/leaderboard", "/sessions/*/stats")
                .hasAnyRole("ORGANISER", "PARTICIPANT")
            .anyRequest().hasRole("ORGANISER"))
        .exceptionHandling(e -> e.authenticationEntryPoint(entry).accessDeniedHandler(denied))
        .addFilterBefore(jwt, UsernamePasswordAuthenticationFilter.class)
        .build();
}
```

`JsonAuthEntryPoint` and `JsonAccessDenied` write `{"code":"UNAUTHORIZED","message":"..."}` / `{"code":"FORBIDDEN",...}` with status 401 / 403, exactly like Node. Note the context path `/api/v1` is already stripped in matchers.

### 8.6 A controller

```java
@RestController
@RequestMapping("/sessions")
public class SessionController {
    private final ProcClient db; private final JwtService jwt;
    public SessionController(ProcClient db, JwtService jwt) { this.db = db; this.jwt = jwt; }

    @PostMapping("/{code}/join")
    public ResponseEntity<JsonNode> join(@PathVariable String code, @RequestBody ObjectNode body) {
        body.put("code", code);
        ResponseEntity<JsonNode> r = db.call("sp_participant_join", null, body);
        if (!r.getStatusCode().is2xxSuccessful()) return r;
        ObjectNode data = ((ObjectNode) r.getBody()).deepCopy();
        data.put("token", jwt.participant(data.get("participantId").asInt(), code));
        data.put("role", "participant");
        return ResponseEntity.status(201).body(data);
    }

    @GetMapping("/{code}/state")
    public ResponseEntity<JsonNode> state(@PathVariable String code, @AuthenticationPrincipal AuthUser u) {
        guardSession(u, code);
        return db.call("sp_session_state", u.id(), Map.of("code", code, "role", u.role()));
    }

    @PostMapping("/{code}/next")
    public ResponseEntity<JsonNode> next(@PathVariable String code, @AuthenticationPrincipal AuthUser u) {
        return db.call("sp_session_next", u.id(), Map.of("code", code));
    }

    @PostMapping("/{code}/answers")
    public ResponseEntity<JsonNode> answer(@PathVariable String code, @RequestBody JsonNode body,
                                           @AuthenticationPrincipal AuthUser u) {
        guardSession(u, code);
        return db.call("sp_submission_create", u.id(), body);
    }

    private void guardSession(AuthUser u, String code) {
        if ("participant".equals(u.role()) && !code.equals(u.session()))
            throw new ForbiddenException("Token is for another session");
    }
}
```

Login uses `BCryptPasswordEncoder(12)`. Spring's `$2a$` hashes and Node bcrypt's `$2b$` hashes verify each other, so an organiser registered through Node can log in through Spring.

### 8.7 Matching Node's behaviour (checklist)

- [ ] Same status codes for every case (run `contract-tests` against both, 4.5)
- [ ] Same error body shape `{code, message, details?}` from `GlobalExceptionHandler` (`@RestControllerAdvice`): malformed JSON → 400 `VALIDATION`, unknown route → 404 `NOT_FOUND`, anything else → 500 `INTERNAL`
- [ ] Same date format: ISO-8601 UTC with `Z` (comes from the DB JSON, so already identical)
- [ ] Same CORS origins and headers
- [ ] Same rate limit on `/auth/*` (Bucket4j or a simple in-memory filter)
- [ ] Contract tests compare `status` and `code`, not the human `message`, because validator messages differ slightly between stacks

### 8.8 Tests and Dockerfile

Tests: `@SpringBootTest(webEnvironment = RANDOM_PORT)` + `TestRestTemplate`, running the same full-quiz flow as 7.8 against the CI MySQL.

```dockerfile
FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY api-spring/ .
RUN ./mvnw -B -DskipTests package

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /src/target/*.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
```

## 9. Web frontend (FUWEB)

A React + Vite single-page app that covers every feature for both roles, with a typed API client generated from `openapi.yaml` and one env variable that switches between the Node and Spring API.

### 9.1 Get the framework approved (week 1)

Send the teacher one short message: "For the FUWEB frontend I plan React 19 + Vite + TypeScript, Tailwind CSS for responsive layout, React Router and TanStack Query. OK?" Keep the reply (screenshot) for `docs/fuweb/`. Fallback if refused: Vue 3 + Vite + Vuetify, same structure.

### 9.2 Scaffold

```bash
npm create vite@latest web -- --template react-ts
cd web
npm i react-router-dom @tanstack/react-query openapi-fetch qrcode.react clsx
npm i -D openapi-typescript tailwindcss @tailwindcss/vite eslint prettier
npx openapi-typescript ../api-spec/openapi.yaml -o src/api/schema.d.ts
```

Add to `package.json` scripts: `"gen:api": "openapi-typescript ../api-spec/openapi.yaml -o src/api/schema.d.ts"`, `"typecheck": "tsc --noEmit"`. Re-run `gen:api` every time the spec changes; TypeScript then shows you every screen that breaks.

`.env.development`:

```ini
VITE_API_URL=http://localhost:8080/api/v1     # Node or Spring, whichever runs
# VITE_API_URL=http://localhost:4010          # Prism mock (6.5)
```

### 9.3 API client with auth

```ts
// src/api/client.ts
import createClient from 'openapi-fetch';
import type { paths } from './schema';

export const api = createClient<paths>({ baseUrl: import.meta.env.VITE_API_URL });

api.use({
  onRequest({ request }) {
    const token = sessionStorage.getItem('pq_token');
    if (token) request.headers.set('Authorization', `Bearer ${token}`);
    return request;
  },
  onResponse({ response }) {
    if (response.status === 401) { sessionStorage.removeItem('pq_token'); location.assign('/login'); }
    return response;
  },
});
```

Token storage choice (write it in the docs): `sessionStorage` (cleared when the tab closes) for the participant guest token; organiser token in `sessionStorage` too. Mention the XSS trade-off vs httpOnly cookies, and that React escapes output by default.

### 9.4 The polling hook (shared by every live screen)

```ts
// src/hooks/useSessionState.ts
import { useQuery } from '@tanstack/react-query';
import { api } from '../api/client';

export function useSessionState(code: string) {
  return useQuery({
    queryKey: ['state', code],
    queryFn: async () => {
      const { data, error } = await api.GET('/sessions/{code}/state', { params: { path: { code } } });
      if (error) throw error;
      return { ...data, clientOffsetMs: Date.parse(data.serverTime) - Date.now() };
    },
    refetchInterval: (q) => (q.state.data?.status === 'COMPLETED' ? false : 1000),
  });
}

// countdown: secondsLeft = (Date.parse(closesAt) - (Date.now() + clientOffsetMs)) / 1000
```

### 9.5 Screens and routes

| Route | Role | What it shows |
| --- | --- | --- |
| `/login`, `/register` | organiser | Forms with inline validation errors from the API |
| `/events` | organiser | Event overview (cards on mobile, table on desktop) |
| `/events/new`, `/events/:id` | organiser | Event form; assigned questions with drag-to-reorder and time-limit override; "Start Quiz" button |
| `/questions` | organiser | Question bank: search, filter by category, create/edit modal with 2–6 options and one correct |
| `/host/:code` | organiser | Live dashboard: big code + QR (`<QRCodeSVG value={joinUrl}/>`), participant list (remove, lock), Begin / Next / Finish, timer, answer stats bar, live leaderboard |
| `/join` and `/join/:code` | participant | Enter code (prefilled from QR link) + pseudonym |
| `/play/:code` | participant | Waiting room → question + countdown + option buttons → "answer locked" → result after close → final leaderboard |
| `/events/:id/results` | organiser | Past sessions and final rankings |

### 9.6 Responsive rules

- Mobile-first Tailwind classes (`grid-cols-1 md:grid-cols-2 lg:grid-cols-3`). Test at 360 px, 768 px, 1280 px in DevTools device mode and keep screenshots for the docs.
- Option buttons ≥ 48 px tall, full width on phones.
- The host dashboard works on a laptop projected on a screen: large code (`text-6xl`), high contrast.
- Accessibility basics: labels on all inputs, focus states visible, `aria-live="polite"` on the timer and "answer received" messages.

### 9.7 Build and serve

`npm run build` → `web/dist/`, served as static files by Caddy (section 13). Add `try_files {path} /index.html` so React Router deep links work.

## 10. Desktop app — JavaFX (JAVA3)

A JavaFX 21 app with FXML views, one `ApiClient` class over `java.net.http.HttpClient`, and the same screens as the web app. The API base URL lives in a settings file, so switching Node ↔ Spring is a one-line change you can demo live.

### 10.1 Scaffold

IntelliJ → New Project → **JavaFX** generator → Maven, JDK 21, group `lu.pubquiz`, artifact `desktop`, location `pubquiz/desktop`. Then add to `pom.xml`:

```xml
<dependency><groupId>com.fasterxml.jackson.core</groupId><artifactId>jackson-databind</artifactId><version>2.18.2</version></dependency>
<dependency><groupId>com.fasterxml.jackson.datatype</groupId><artifactId>jackson-datatype-jsr310</artifactId><version>2.18.2</version></dependency>
<dependency><groupId>com.google.zxing</groupId><artifactId>javase</artifactId><version>3.5.3</version></dependency> <!-- QR on host screen -->
```

Run with `./mvnw javafx:run`. Add the Maven wrapper (`mvn wrapper:wrapper`) so CI (4.6) works.

Structure:

```text
desktop/src/main/java/lu/pubquiz/desktop/
├── App.java                 # loads login.fxml, holds the Stage
├── Navigator.java           # swaps scenes: navigator.go("events")
├── api/ApiClient.java       # HTTP + JSON + token
├── api/ApiException.java    # carries status + code + message
├── model/                   # records: Event, Question, Option, SessionState, LeaderboardRow
├── controller/              # LoginController, EventsController, EventEditController,
│                            # QuestionBankController, HostController, JoinController, PlayController
└── util/Countdown.java
desktop/src/main/resources/lu/pubquiz/desktop/
├── view/*.fxml              # edit with Scene Builder
├── css/app.css
└── config.properties        # api.baseUrl=http://localhost:8080/api/v1
```

### 10.2 `ApiClient`

```java
public class ApiClient {
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    private final ObjectMapper json = new ObjectMapper().registerModule(new JavaTimeModule())
            .configure(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES, false);
    private final String baseUrl;
    private String token;

    public ApiClient(String baseUrl) { this.baseUrl = baseUrl; }
    public void setToken(String token) { this.token = token; }

    public <T> T get(String path, Class<T> type) throws ApiException { return send("GET", path, null, type); }
    public <T> T post(String path, Object body, Class<T> type) throws ApiException { return send("POST", path, body, type); }

    private <T> T send(String method, String path, Object body, Class<T> type) throws ApiException {
        try {
            var b = HttpRequest.newBuilder(URI.create(baseUrl + path))
                    .timeout(Duration.ofSeconds(10))
                    .header("Content-Type", "application/json")
                    .method(method, body == null ? HttpRequest.BodyPublishers.noBody()
                            : HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body)));
            if (token != null) b.header("Authorization", "Bearer " + token);
            HttpResponse<String> res = http.send(b.build(), HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() >= 400) {
                JsonNode err = json.readTree(res.body());
                throw new ApiException(res.statusCode(), err.path("code").asText(), err.path("message").asText());
            }
            return type == Void.class ? null : json.readValue(res.body(), type);
        } catch (IOException | InterruptedException e) {
            throw new ApiException(0, "NETWORK", "Server not reachable");
        }
    }
}
```

### 10.3 Never block the UI thread

Every call runs in a `javafx.concurrent.Task`; results go back with `setOnSucceeded`. Live screens poll with a `ScheduledService`:

```java
ScheduledService<SessionState> poller = new ScheduledService<>() {
    @Override protected Task<SessionState> createTask() {
        return new Task<>() {
            @Override protected SessionState call() throws Exception {
                return api.get("/sessions/" + code + "/state", SessionState.class);
            }
        };
    }
};
poller.setPeriod(Duration.seconds(1));
poller.setOnSucceeded(e -> render(poller.getValue()));   // runs on FX thread
poller.start();
// stop it in the controller's close/navigation handler: poller.cancel();
```

### 10.4 Screens

Same list as 9.5: login/register, events, event editor (`TableView` + up/down buttons for order), question bank (`TableView` + edit dialog), host dashboard (code, QR via ZXing → `WritableImage`, participant `ListView`, Begin/Next/Finish, `ProgressBar` timer, `BarChart` for answer stats, leaderboard `TableView`), join, play. Use `css/app.css` for a consistent look; teachers do look at it.

### 10.5 Settings dialog (the interchangeability demo)

A "Server" menu item opens a dialog to edit `api.baseUrl`, saved with `java.util.prefs.Preferences`. In your video: run a quiz on Node, switch the URL to Spring, keep playing. That 20-second clip proves the requirement better than any paragraph.

### 10.6 Packaging (optional, nice for grading)

`./mvnw javafx:jlink` or `jpackage` produces a runnable app image; attach it to a GitHub Release so the teacher can run it without IntelliJ.

## 11. Android app (JAVA3)

Kotlin + Jetpack Compose, MVVM, Retrofit for the API, a coroutine loop for polling, and Google's code scanner for QR join. Ask the teacher in week 1 to approve: Compose, Retrofit/OkHttp, kotlinx.serialization, ML Kit code scanner.

### 11.1 Create the project

Android Studio → New Project → **Empty Activity (Compose)** → name `PubQuiz`, package `lu.pubquiz.android`, location `pubquiz/android`, language Kotlin, min SDK 26, build config Kotlin DSL.

`gradle/libs.versions.toml` additions (use the latest versions Android Studio suggests):

```toml
[versions]
retrofit = "2.11.0"
okhttp = "4.12.0"
serialization = "1.7.3"
navigation = "2.8.5"
datastore = "1.1.1"
codescanner = "16.1.0"

[libraries]
retrofit = { module = "com.squareup.retrofit2:retrofit", version.ref = "retrofit" }
retrofit-kotlinx = { module = "com.squareup.retrofit2:converter-kotlinx-serialization", version.ref = "retrofit" }
okhttp-logging = { module = "com.squareup.okhttp3:logging-interceptor", version.ref = "okhttp" }
kotlinx-serialization = { module = "org.jetbrains.kotlinx:kotlinx-serialization-json", version.ref = "serialization" }
navigation-compose = { module = "androidx.navigation:navigation-compose", version.ref = "navigation" }
datastore = { module = "androidx.datastore:datastore-preferences", version.ref = "datastore" }
code-scanner = { module = "com.google.android.gms:play-services-code-scanner", version.ref = "codescanner" }
```

Apply `kotlin("plugin.serialization")` in `app/build.gradle.kts`, add the libraries, and in `AndroidManifest.xml` add `<uses-permission android:name="android.permission.INTERNET"/>`.

Structure:

```text
app/src/main/java/lu/pubquiz/android/
├── MainActivity.kt          # NavHost
├── data/
│   ├── api/PubQuizApi.kt    # Retrofit interface
│   ├── api/Dto.kt           # @Serializable data classes
│   ├── api/AuthInterceptor.kt
│   ├── TokenStore.kt        # DataStore
│   └── Repository.kt
├── ui/
│   ├── login/  events/  questions/  host/  join/  play/  leaderboard/
│   │   └── XxxScreen.kt + XxxViewModel.kt
│   └── theme/
└── PubQuizApp.kt            # Application: builds Retrofit once (manual DI)
```

### 11.2 Retrofit interface

```kotlin
interface PubQuizApi {
    @POST("auth/login") suspend fun login(@Body body: LoginRequest): TokenResponse
    @GET("events") suspend fun events(): List<EventDto>
    @POST("events/{id}/sessions") suspend fun startSession(@Path("id") eventId: Int): SessionCreated
    @POST("sessions/{code}/join") suspend fun join(@Path("code") code: String, @Body body: JoinRequest): JoinResponse
    @GET("sessions/{code}/state") suspend fun state(@Path("code") code: String): SessionState
    @POST("sessions/{code}/begin") suspend fun begin(@Path("code") code: String)
    @POST("sessions/{code}/next") suspend fun next(@Path("code") code: String)
    @POST("sessions/{code}/finish") suspend fun finish(@Path("code") code: String)
    @POST("sessions/{code}/answers") suspend fun answer(@Path("code") code: String, @Body body: AnswerRequest): AnswerAccepted
    @GET("sessions/{code}/leaderboard") suspend fun leaderboard(@Path("code") code: String): List<LeaderboardRow>
    // + questions, categories, event CRUD
}
```

Base URL in `BuildConfig`: `buildConfigField("String", "API_URL", "\"http://10.0.2.2:8080/api/v1/\"")` for the emulator (10.0.2.2 = your PC's localhost), the server URL in the `release` build type. For plain HTTP during development, add `res/xml/network_security_config.xml` allowing cleartext only for `10.0.2.2`.

### 11.3 Polling in a ViewModel

```kotlin
class PlayViewModel(private val repo: Repository, private val code: String) : ViewModel() {
    private val _state = MutableStateFlow<SessionState?>(null)
    val state: StateFlow<SessionState?> = _state
    private var offsetMs = 0L

    init {
        viewModelScope.launch {
            while (isActive) {
                runCatching { repo.state(code) }.onSuccess {
                    offsetMs = Instant.parse(it.serverTime).toEpochMilli() - System.currentTimeMillis()
                    _state.value = it
                }
                if (_state.value?.status == "COMPLETED") break
                delay(1000)
            }
        }
    }

    fun secondsLeft(): Long = _state.value?.closesAt?.let {
        ((Instant.parse(it).toEpochMilli() - (System.currentTimeMillis() + offsetMs)) / 1000).coerceAtLeast(0)
    } ?: 0

    fun answer(questionId: Int, optionId: Int) = viewModelScope.launch {
        runCatching { repo.answer(code, questionId, optionId) }  // show 409 TIME_UP nicely
    }
}
```

Polling stops automatically when the screen leaves (the `viewModelScope` is cancelled).

### 11.4 QR join and deep link

```kotlin
val scanner = GmsBarcodeScanning.getClient(context,
    GmsBarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build())
scanner.startScan().addOnSuccessListener { barcode ->
    val code = Uri.parse(barcode.rawValue).getQueryParameter("code") ?: barcode.rawValue
    navController.navigate("join/$code")
}
```

Google's code scanner needs **no camera permission** (Play services handles the camera). Also register an intent filter for `pubquiz://join` so scanning with the phone's camera app opens your app directly.

### 11.5 Storage decisions (write them down)

- Organiser JWT → DataStore (app-private storage). Mention Android Keystore encryption as the hardening step.
- Participant guest token + session code → memory + DataStore, so an app restart during a quiz rejoins the same session; deleted when the session is `COMPLETED`.
- Questions, scores, leaderboards → **never stored locally**; always from the API (single source of truth).
- Last used pseudonym → DataStore (convenience).

### 11.6 Screens

Same feature set as 9.5, adapted to phone UX: bottom navigation for organiser (Events, Questions, Profile), full-screen host mode, large tappable answer tiles (2x2 grid, colour + letter, never colour only), haptic feedback on submit, a "time is up" state. Support portrait and landscape (Compose `WindowSizeClass`).

## 12. iOS app (MOBAP)

SwiftUI with only Apple frameworks (URLSession, Keychain/Security, VisionKit, Core Image), so the framework approval is a formality. MOBAP adds four hard requirements: EN + FR (or DE) selectable in the app, responsive on all devices, JWT auth, and justified storage choices.

### 12.1 Create the project

Xcode → New Project → iOS **App** → Product Name `PubQuiz`, Interface SwiftUI, Language Swift, bundle id `lu.pubquiz.ios`, minimum deployment iOS 17, save inside `pubquiz/ios/`. Then:

- Project → Info → Localizations → **+ French** (or German).
- File → New → **String Catalog** → `Localizable.xcstrings`. Xcode fills it automatically from every `Text("...")` when you build.
- Info.plist: `NSCameraUsageDescription` = "Scan the quiz QR code to join" (localized too).
- For HTTP during dev: App Transport Security exception for `localhost` only. Production uses HTTPS (section 13), so no exception ships.

Structure:

```text
ios/PubQuiz/
├── PubQuizApp.swift            # @main, injects AppState + locale
├── Core/
│   ├── APIClient.swift         # async/await, JWT header, error mapping
│   ├── Keychain.swift          # save/read/delete token
│   ├── Models.swift            # Codable structs
│   └── AppState.swift          # @Observable: auth, language, server URL
├── Features/
│   ├── Auth/  Events/  Questions/  Host/  Join/  Play/  Leaderboard/  Settings/
│   │   └── XxxView.swift + XxxViewModel.swift
├── Resources/Localizable.xcstrings
└── Assets.xcassets
```

### 12.2 `APIClient`

```swift
struct APIError: Error, Decodable { let code: String; let message: String; var status: Int = 0
    enum CodingKeys: String, CodingKey { case code, message } }

final class APIClient {
    var baseURL: URL
    var token: String?
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: s))
        }
        return d
    }()

    init(baseURL: URL) { self.baseURL = baseURL }

    func send<T: Decodable>(_ method: String, _ path: String, body: Encodable? = nil) async throws -> T {
        var req = URLRequest(url: baseURL.appending(path: path))
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { req.httpBody = try JSONEncoder().encode(body) }
        let (data, res) = try await URLSession.shared.data(for: req)
        let status = (res as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            var err = (try? decoder.decode(APIError.self, from: data)) ?? APIError(code: "UNKNOWN", message: "")
            err.status = status
            throw err
        }
        return try decoder.decode(T.self, from: data)
    }
}
```

### 12.3 Keychain for the JWT

```swift
enum Keychain {
    static func save(_ value: String, key: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
    static func read(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    static func delete(_ key: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key] as CFDictionary)
    }
}
```

### 12.4 In-app language picker (required)

```swift
@main
struct PubQuizApp: App {
    @AppStorage("appLanguage") private var lang = Locale.current.language.languageCode?.identifier ?? "en"
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.locale, Locale(identifier: lang))
        }
    }
}

// SettingsView
Picker("Language", selection: $lang) {
    Text("English").tag("en")
    Text("Français").tag("fr")
}
```

`Text("Join quiz")` follows the environment locale. For strings built in code use `String(localized: "Time is up", locale: Locale(identifier: lang))`. Also localize: date/number formatting (automatic with `.formatted()`), API error codes (map `TIME_UP`, `NOT_OPEN`, `CONFLICT` to localized messages, never show raw server text), camera permission text. Quiz **content** (questions) stays in the language the organiser typed it; say so in the docs.

### 12.5 Polling, timer, QR

- Polling: a `.task(id: code) { while !Task.isCancelled { await vm.refresh(); try? await Task.sleep(for: .seconds(1)) } }` on the play and host views. SwiftUI cancels it when the view disappears.
- Countdown: `TimelineView(.periodic(from: .now, by: 0.2))` computing `closesAt - (now + serverOffset)`; a `ProgressView(value:)` ring.
- Scan: VisionKit `DataScannerViewController` (wrapped in `UIViewControllerRepresentable`) with `recognizedDataTypes: [.barcode(symbologies: [.qr])]`; fallback text field for the 6-character code.
- Show QR (organiser): Core Image `CIFilter.qrCodeGenerator()`, scaled with `.interpolation(.none)`.
- Deep link: URL type `pubquiz`, handle `pubquiz://join?code=...` with `.onOpenURL`.

### 12.6 Responsive layout

- Use `NavigationSplitView` so iPad and landscape iPhone show list + detail side by side, iPhone portrait shows a stack.
- Answer grid: `LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))])` adapts 1–4 columns.
- Support Dynamic Type (no fixed font sizes), Dark Mode (system colours), and test on iPhone SE, iPhone 16 Pro Max and iPad simulators. Screenshot each for the docs.

### 12.7 Storage best practice (answer the brief's two questions explicitly)

| Data | Where | Why |
| --- | --- | --- |
| Organiser account, questions, events, sessions, answers, scores, leaderboards, audit | **Server database** | Shared by all clients, must survive device loss, must be authoritative (anti-cheat) |
| Organiser JWT | **Keychain** (`AfterFirstUnlockThisDeviceOnly`) | Secret; encrypted by iOS; not in backups to other devices |
| Participant guest token + current session code | **Keychain**, deleted when session completes | Lets the player reconnect after the app is killed mid-quiz |
| App language, last pseudonym, server URL (debug) | **UserDefaults / `@AppStorage`** | Non-sensitive preferences |
| Cached event list (optional) | Memory only, refreshed on open | Avoids stale data; no offline editing needed |
| Passwords | **Nowhere** on device | Sent once over HTTPS, then only the token is kept |

### 12.8 MOBAP deliverables

- **Mock-ups** (Figma, before coding, done by 15 March): login, events list, host dashboard, join, question screen, answer locked, results, settings/language; one iPhone + one iPad frame each; arrows showing navigation flow. Export PDF → `docs/mobap/mockups.pdf`.
- **Documentation:** architecture (MVVM diagram), API client + JWT flow, storage table above, localization approach, responsive approach, framework decision, screenshots EN and FR.
- **Video** (3–5 min): login, create question, start quiz, join from second simulator by QR, answer, timer runs out, leaderboard, switch language to French live, rotate to landscape / iPad.

## 13. Deployment on the school Ubuntu server

One `docker compose up -d` runs MySQL, both APIs, and Caddy serving the web app. Caddy exposes `/node/api/v1` and `/spring/api/v1` side by side, plus `/api/v1` pointing at whichever one you choose, so the swap is a config change.

### 13.1 `deploy/docker-compose.yml`

```yaml
name: pubquiz
services:
  db:
    image: mysql:8.4
    container_name: pubquiz-db
    restart: unless-stopped
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASS}
      TZ: UTC
    command: ["--default-time-zone=+00:00"]
    volumes:
      - dbdata:/var/lib/mysql
    ports: ["127.0.0.1:3306:3306"]   # only reachable from the server itself (Workbench via SSH tunnel)
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "127.0.0.1", "-p${DB_ROOT_PASS}"]
      interval: 5s
      retries: 30

  db-init:                           # one-shot: docker compose run --rm db-init
    image: mysql:8.4
    profiles: ["init"]
    depends_on: { db: { condition: service_healthy } }
    environment: { DB_HOST: db, DB_USER: root, DB_PASS: "${DB_ROOT_PASS}", SEED: "${SEED:-1}" }
    volumes: ["../database:/database:ro"]
    entrypoint: ["bash", "/database/build.sh"]

  api-node:
    build: { context: .., dockerfile: api-node/Dockerfile }
    restart: unless-stopped
    env_file: .env
    environment: { DB_HOST: db, DB_USER: pubquiz_app, DB_PASS: "${DB_APP_PASS}" }
    depends_on: { db: { condition: service_healthy } }
    ports: ["127.0.0.1:${NODE_PORT:-8081}:8080"]

  api-spring:
    build: { context: .., dockerfile: api-spring/Dockerfile }
    restart: unless-stopped
    env_file: .env
    environment: { DB_HOST: db, DB_USER: pubquiz_app, DB_PASS: "${DB_APP_PASS}" }
    depends_on: { db: { condition: service_healthy } }
    ports: ["127.0.0.1:${SPRING_PORT:-8082}:8080"]

  caddy:
    image: caddy:2
    restart: unless-stopped
    ports: ["80:80", "443:443"]
    environment: { SITE: "${SITE:-:80}", DEFAULT_API: "${DEFAULT_API:-api-node}" }
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ../web/dist:/srv/web:ro
      - caddydata:/data
    depends_on: [api-node, api-spring]

volumes:
  dbdata:
  caddydata:
```

`deploy/.env.example` (copy to `.env`, never commit `.env`):

```ini
DB_ROOT_PASS=change-me-root
DB_APP_PASS=change-me-app
DB_NAME=pubquiz
DB_PORT=3306
JWT_SECRET=replace-with-64-random-hex-chars
CORS_ORIGINS=http://localhost:5173,https://pubquiz.example.lu
SITE=:80
DEFAULT_API=api-node
NODE_PORT=8081
SPRING_PORT=8082
```

The passwords in `02_users_grants.sql` must match `DB_APP_PASS`; simplest is to make `build.sh` substitute them from env with `sed` before running the file.

### 13.2 `deploy/Caddyfile`

```text
{$SITE} {
    encode gzip

    handle_path /node/* {
        reverse_proxy api-node:8080
    }
    handle_path /spring/* {
        reverse_proxy api-spring:8080
    }
    handle /api/* {
        reverse_proxy {$DEFAULT_API}:8080
    }
    handle {
        root * /srv/web
        try_files {path} /index.html
        file_server
    }
}
```

So `https://<server>/node/api/v1/health` hits Node, `/spring/api/v1/health` hits Spring, `/api/v1/...` hits the default. Changing `DEFAULT_API=api-spring` and `docker compose up -d caddy` swaps the backend for every client at once.

### 13.3 Server setup, step by step

1. `ssh <you>@<server>`; `sudo apt update && sudo apt upgrade -y`.
2. Install Docker: `curl -fsSL https://get.docker.com | sh`, then `sudo usermod -aG docker $USER`, log out and back in, `docker compose version`.
3. Firewall: `sudo ufw allow OpenSSH && sudo ufw allow 80,443/tcp && sudo ufw enable`. Port 3306 stays closed (bound to 127.0.0.1).
4. `git clone https://github.com/<you>/pubquiz.git && cd pubquiz/deploy && cp .env.example .env && nano .env` (generate secrets with `openssl rand -hex 32`).
5. Build the web app: on the server `docker run --rm -v "$PWD/../web":/w -w /w node:22 sh -c "npm ci && VITE_API_URL=/api/v1 npm run build"` (or build in CI and download the artifact).
6. `docker compose up -d db` → wait healthy → `docker compose run --rm db-init` → `docker compose up -d --build`.
7. Check: `curl http://localhost/node/api/v1/health` and `/spring/api/v1/health` both return `{"status":"ok"}`.
8. HTTPS: with a real domain pointing at the server, set `SITE=pubquiz.yourdomain.lu` and Caddy gets a Let's Encrypt certificate automatically. With only an IP / school-internal name, keep `:80` or use `tls internal` and note it in the docs.
9. Cron the backup (5.10). Test a restore once.
10. Workbench access for the screencast: Workbench → Standard TCP/IP over SSH → SSH host = server, MySQL host = 127.0.0.1:3306.

### 13.4 Running everything locally (put this in the README)

```bash
cd deploy && cp .env.example .env
docker compose up -d db && docker compose run --rm db-init
docker compose up -d --build api-node api-spring
cd ../web && npm i && npm run dev           # http://localhost:5173
# Android emulator: http://10.0.2.2:8081/api/v1 ; iOS simulator: http://localhost:8081/api/v1
```

## 14. Testing, screencasts and videos

Three automated layers run in CI (SQL tests, API tests per stack, contract tests against both APIs); one scripted manual run covers the real devices; three recordings prove it to BASDO3, MOBAP and your own demo.

### 14.1 Test layers

| Layer | Where | Tool | Counts for |
| --- | --- | --- | --- |
| Stored procedures | `database/tests/` | SQL + `run_tests.sh` | BASDO3 test scripts |
| Node API | `api-node/test/` | Vitest + supertest | FUWEB |
| Spring API | `api-spring/src/test/` | JUnit 5 + TestRestTemplate | JAVA3 |
| Contract (both APIs) | `contract-tests/` | Vitest + fetch + ajv | Interchangeability proof |
| Web | `web/src/**/*.test.tsx` (a few) | Vitest + Testing Library | FUWEB (nice to have) |
| Android | `app/src/test/` | JUnit + coroutines-test for ViewModels | JAVA3 (nice to have) |
| iOS | `PubQuizTests/` | XCTest for APIClient decoding + ViewModel | MOBAP (nice to have) |

### 14.2 Manual end-to-end script (run before every recording)

1. Fresh DB: `docker compose run --rm db-init`.
2. Web: register organiser, create 3 categories, 5 questions (one 10-second question), one event, assign and reorder questions.
3. Web: Start Quiz → code + QR shown.
4. Android emulator joins by QR, iOS simulator joins by code, desktop app joins as third player.
5. Organiser removes the desktop player, locks the room, presses Begin.
6. Each question: phones answer, one answers late (expect "time is up"), organiser views stats, presses Next.
7. Finish: leaderboard identical on all 4 screens.
8. Swap `DEFAULT_API` to Spring, repeat steps 3–7 with the desktop app as organiser.
9. Check `audit_log` shows every action, including the late answer failure.

### 14.3 Recording setup

- Tool: OBS Studio (free). 1920x1080, 30 fps, MP4. Scenes: full screen, terminal + Workbench side by side, emulator + simulator side by side.
- Mic: talk over it (teachers grade understanding). Write a 10-line script first.
- Keep each video under 5 minutes; edit out waiting with the free Shotcut or DaVinci Resolve.
- Upload unlisted to YouTube or OneDrive and put the links in the docs and the Moodle post.

### 14.4 BASDO3 screencast script (about 6 min)

1. Show the PDM in Workbench, 20 seconds.
2. Terminal: `bash database/build.sh` building from scratch.
3. `bash database/tests/run_tests.sh`, scroll the PASS list; explain 3 tests: JSON schema rejection, SQL injection stored as text, rollback leaves no partial question.
4. Workbench: connect as `pubquiz_app`, try `SELECT * FROM organiser` → access denied; `CALL sp_question_list(...)` works.
5. Show `audit_log` rows from the test run, including failures.
6. Run `backup.sh`, drop a table, run `restore.sh`, show data back.

### 14.5 Other videos

- **MOBAP** (3–5 min): see 12.8.
- **Overall demo** (optional but strong, 4 min): the manual script 14.2 with all four clients and the live Node → Spring swap. Reuse it for the final presentation if there is one.

## 15. Final documentation and deliverables

Write the docs as Markdown in `docs/`, one folder per course, and export each to PDF at the end (VS Code "Markdown PDF" extension or `pandoc`). Most content is already produced along the way (diagrams, test output, screenshots), so the last two weeks are assembling, not inventing.

### 15.1 BASDO3 — `docs/basdo3/BASDO3_PubQuiz_Documentation.pdf`

1. Introduction and scope (1 page): what the DB does, MySQL version, multiple-choice scope decision.
2. Conceptual Data Model: diagram + entity/relationship descriptions + business rules.
3. Physical Data Model: Workbench diagram, table-by-table attribute list (type, NN, UQ, default, CHECK), FK actions and why.
4. Teacher feedback and changes made (shows Part 1 step 3).
5. Schema creation script: how to run `build.sh`; the full SQL in an appendix.
6. Stored procedures: one table row per procedure (name, purpose, input JSON with example, output JSON, error codes, transaction yes/no).
7. JSON contract: standard response, error code list, JSON schemas.
8. Security measures: EXECUTE-only app user + DEFINER procedures, JSON schema validation, input validation, parameterized calls from the APIs, no direct table access, password hashing in API, generic error messages.
9. Transaction management: which procedures use transactions and why (question + options, finish quiz).
10. Error management: handler pattern, SQLSTATE mapping table.
11. Audit trail: design, what is logged, tamper resistance, retention, example rows, why it matters.
12. Backup and recovery plan: schedule, retention, RPO/RTO, restore steps, test log.
13. Test scripts: list of scenarios, how to run, results screenshot, screencast link.

### 15.2 FUWEB — `docs/fuweb/`

- Public links: Redoc URL, Swagger UI URL, raw `openapi.yaml` URL, deployed web app URL. **These links go in the Moodle post.**
- Framework choice + teacher approval screenshot.
- Node API architecture: request flow (JWT → validator → procedure), JWT design (claims, expiry, secret handling), security (helmet, CORS, rate limit, bcrypt).
- Responsive design evidence: screenshots at 360 / 768 / 1280 px.

### 15.3 JAVA3 — `docs/java3/`

- Spring API architecture, security config, how interchangeability is guaranteed (shared spec, shared JWT, contract tests in CI with screenshot of both green matrix jobs).
- Desktop app: screens, threading model, settings dialog.
- Android app: architecture (MVVM), libraries + approval, storage decisions, screenshots, APK download link (Actions artifact or Release).

### 15.4 MOBAP — `docs/mobap/`

Mock-ups PDF, documentation (12.8), video link.

### 15.5 Root `README.md` (the front door)

Project summary, architecture diagram, links to every doc and video, "run locally in 5 commands" (13.4), CI badges, folder table, team/author.

### 15.6 Final release checklist

- [ ] All CI workflows green on `main`
- [ ] `git tag v1.0.0 && git push --tags` → deploy workflow ran (or manual deploy done)
- [ ] GitHub Release `v1.0.0` with APK, desktop app image, PDF docs attached
- [ ] Public docs URL opens in a private browser window (proves it is public)
- [ ] Server running, demo organiser account + demo event seeded, credentials in the docs
- [ ] Moodle posts done for each course, with links
- [ ] Videos uploaded and links tested while logged out
- [ ] Secrets rotated from the example values; no `.env` in git history (`git log --all -- '*.env'` shows nothing)

## 16. Day-by-day plan (4 Dec 2026 → 28 May 2027)

There are 99 working weekdays between now and the assumed deadline once holidays are removed. Monday to Thursday each get one task of about 1.5 h; **every Friday is a lazy/catch-up day** with nothing new on it. The last two days before the deadline are empty on purpose. Tick each box as you go; section numbers point to the how-to.

**Hard dates:** framework approvals asked by 8 Dec · CDM + PDM validated 22 Jan · public API docs live 17 Dec (then kept updated) · MOBAP mock-ups 15 Mar · submit 26 May · deadline 28 May.

### Week 0 · Fri 4 Dec — get going

- [ ] **Fri 4 Dec** — Install the toolchain (3.1), claim the GitHub Student Pack, create the root folder and skeleton, first commit, `gh repo create` (3.2–3.4).

### Week 1 · 7–11 Dec — repo, approvals, CDM

- [ ] **Mon 7 Dec** — Repo settings, Pages source, secrets, branch ruleset, Project board, PR template, README skeleton (3.5–3.6).
- [ ] **Tue 8 Dec** — Send approval messages: web framework, Android libraries, iOS "Apple-only", JavaFX. Ask each teacher for the real deadlines and the Mac situation. Add placeholder `spec.yml` + `docs.yml` workflows (4.1, 4.9).
- [ ] **Wed 9 Dec** — CDM draft: entities, attributes, relationships, cardinalities (5.1).
- [ ] **Thu 10 Dec** — CDM final + business rules list; export PNG/PDF to `docs/basdo3/`.
- [ ] **Fri 11 Dec** — Catch-up day.

### Week 2 · 14–18 Dec — the API contract

- [ ] **Mon 14 Dec** — `openapi.yaml`: info, servers, security scheme, shared schemas (Error, Token, Login) (6.2).
- [ ] **Tue 15 Dec** — Paths: auth, categories, questions, with examples and error responses.
- [ ] **Wed 16 Dec** — Paths: events, event questions, sessions, join, state, answers, stats, leaderboard (6.1).
- [ ] **Thu 17 Dec** — Redocly lint clean, `docs.yml` publishes; open the public URL in a private window; try the Prism mock (6.3–6.5).
- [ ] **Fri 18 Dec** — Catch-up day. Christmas break: nothing until 4 Jan.

### Week 3 · 4–8 Jan — physical model and schema

- [ ] **Mon 4 Jan** — Workbench PDM part 1: organiser, category, question, answer\_option, event, event\_question (5.2).
- [ ] **Tue 5 Jan** — PDM part 2: quiz\_session, participant, submission, audit\_log, json\_schema; all PK/FK/UQ/CHECK.
- [ ] **Wed 6 Jan** — Write `01_schema.sql`, run it in a local MySQL container, compare with Workbench forward-engineer output.
- [ ] **Thu 7 Jan** — `02_users_grants.sql`, `build.sh`, `db.yml` workflow green (4.2, 5.3, 5.8).
- [ ] **Fri 8 Jan** — Catch-up day.

### Week 4 · 11–15 Jan — procedure foundations

- [ ] **Mon 11 Jan** — `000_helpers.sql` (fn\_ok, fn\_error, sp\_audit\_write, sp\_validate) + `03_json_schemas.sql` (5.4).
- [ ] **Tue 12 Jan** — Organiser procedures: register, get\_for\_login, audit\_login.
- [ ] **Wed 13 Jan** — Category procedures + `sp_question_create`, get, list (5.5).
- [ ] **Thu 14 Jan** — Question update/archive; test framework + `run_tests.sh` (5.11).
- [ ] **Fri 15 Jan** — Catch-up day.

### Week 5 · 18–22 Jan — events + model validation

- [ ] **Mon 18 Jan** — Question test file (valid, schema errors, two-correct, injection, extra property).
- [ ] **Tue 19 Jan** — Event procedures: create, get (with ordered questions), list, update, delete.
- [ ] **Wed 20 Jan** — Event-question assign, remove, reorder + their tests.
- [ ] **Thu 21 Jan** — Prepare CDM + PDM PDFs and a one-page summary of rules for the teacher.
- [ ] **Fri 22 Jan** — **Not a lazy day: show CDM + PDM to the BASDO3 teacher**, write `feedback.md`.

### Week 6 · 25–29 Jan — the quiz engine

- [ ] **Mon 25 Jan** — Apply teacher feedback to model, schema and procedures.
- [ ] **Tue 26 Jan** — Session: create (code generator), state (lazy close), lock (5.7).
- [ ] **Wed 27 Jan** — Session: begin, next.
- [ ] **Thu 28 Jan** — Participant join/list/remove; `sp_submission_create` (5.6).
- [ ] **Fri 29 Jan** — Catch-up day.

### Week 7 · 1–5 Feb — finish the database

- [ ] **Mon 1 Feb** — Stats, leaderboard, finish (ranks, transaction).
- [ ] **Tue 2 Feb** — Audit list + retention event; `seed/01_demo.sql` with a demo organiser and event.
- [ ] **Wed 3 Feb** — Tests: full session flow, timing, ownership, grants, rollback, audit rows (5.11 checklist).
- [ ] **Thu 4 Feb** — Everything green in CI; tag `db-v1`.
- [ ] **Fri 5 Feb** — Catch-up day. Carnival break: nothing until 15 Feb.

### Week 8 · 15–19 Feb — Node API part 1

- [ ] **Mon 15 Feb** — Scaffold, config, `db.js`, health route, Dockerfile, `api-node.yml` (7.1–7.3, 7.9, 4.3).
- [ ] **Tue 16 Feb** — JWT, auth middleware, register/login/me, rate limit (7.4, 7.6).
- [ ] **Wed 17 Feb** — Category and question routes, OpenAPI validator on (7.5).
- [ ] **Thu 18 Feb** — Event routes.
- [ ] **Fri 19 Feb** — Catch-up day.

### Week 9 · 22–26 Feb — Node API part 2 + contract tests

- [ ] **Mon 22 Feb** — Session routes: start, join, state, begin, next, finish, answers.
- [ ] **Tue 23 Feb** — Participants, lock, stats, leaderboard, results; error handler; response validation clean (7.7).
- [ ] **Wed 24 Feb** — Node tests (auth + full flow), CI green (7.8).
- [ ] **Thu 25 Feb** — `contract-tests/` project: auth + questions tests (4.5).
- [ ] **Fri 26 Feb** — Catch-up day.

### Week 10 · 1–5 Mar — Spring API part 1

- [ ] **Mon 1 Mar** — Contract tests: events + full session flow; `contract.yml` running for Node.
- [ ] **Tue 2 Mar** — Spring scaffold, `application.yml`, `ProcClient`, health, Dockerfile, `api-spring.yml` (8.1–8.3).
- [ ] **Wed 3 Mar** — JwtService, JwtFilter, SecurityConfig, JSON 401/403 handlers (8.4–8.5).
- [ ] **Thu 4 Mar** — Auth, category and question controllers.
- [ ] **Fri 5 Mar** — Catch-up day.

### Week 11 · 8–12 Mar — Spring API part 2 + first deploy + mock-ups

- [ ] **Mon 8 Mar** — Event and session controllers (8.6).
- [ ] **Tue 9 Mar** — Exception handler, rate limit; contract matrix green for **both** APIs (8.7).
- [ ] **Wed 10 Mar** — Spring tests; compose + Caddy locally; first deploy to the school server (13.1–13.3).
- [ ] **Thu 11 Mar** — MOBAP mock-ups in Figma: all main screens, iPhone + iPad frames (12.8).
- [ ] **Fri 12 Mar** — Catch-up day.

### Week 12 · 15–19 Mar — web frontend part 1

- [ ] **Mon 15 Mar** — Finish + export mock-ups (**MOBAP hard date**); web scaffold, Tailwind, `gen:api`, client, router, login/register (9.2–9.3).
- [ ] **Tue 16 Mar** — Events overview + event editor with reorder.
- [ ] **Wed 17 Mar** — Question bank (search, filter, create/edit modal).
- [ ] **Thu 18 Mar** — Host dashboard: code + QR, participant list, remove/lock, Begin/Next/Finish (9.5).
- [ ] **Fri 19 Mar** — Catch-up day.

### Week 13 · 22–26 Mar — web frontend part 2 + desktop start

- [ ] **Mon 22 Mar** — Join + play screens with polling hook and countdown (9.4).
- [ ] **Tue 23 Mar** — Leaderboard, results page; responsive pass at 360/768/1280 with screenshots (9.6).
- [ ] **Wed 24 Mar** — `web.yml`, deploy the web build; FUWEB docs draft with all public links (15.2).
- [ ] **Thu 25 Mar** — Desktop: scaffold, `ApiClient`, navigator, login (10.1–10.2).
- [ ] **Fri 26 Mar** — Catch-up day. Easter break: nothing until 12 Apr.

### Week 14 · 12–16 Apr — desktop + Android start

- [ ] **Mon 12 Apr** — Desktop: events, event editor, question bank.
- [ ] **Tue 13 Apr** — Desktop: host dashboard with `ScheduledService` polling, chart, QR (10.3–10.4).
- [ ] **Wed 14 Apr** — Desktop: join, play, leaderboard, server settings dialog; `desktop.yml` (10.5).
- [ ] **Thu 15 Apr** — Android: project, dependencies, Retrofit, TokenStore, navigation, login (11.1–11.2).
- [ ] **Fri 16 Apr** — Catch-up day.

### Week 15 · 19–23 Apr — Android

- [ ] **Mon 19 Apr** — Events and question screens.
- [ ] **Tue 20 Apr** — Host screen.
- [ ] **Wed 21 Apr** — Join by QR + deep link; play screen with polling ViewModel (11.3–11.4).
- [ ] **Thu 22 Apr** — Leaderboard, landscape layouts, `android.yml` producing the APK (4.7, 11.6).
- [ ] **Fri 23 Apr** — Catch-up day.

### Week 16 · 26–30 Apr — iOS

- [ ] **Mon 26 Apr** — Xcode project, String Catalog, `APIClient`, Keychain, AppState (12.1–12.3).
- [ ] **Tue 27 Apr** — Login, events, questions.
- [ ] **Wed 28 Apr** — Host with generated QR; join with scanner + code fallback (12.5).
- [ ] **Thu 29 Apr** — Play screen, timer, leaderboard.
- [ ] **Fri 30 Apr** — Catch-up day.

### Week 17 · 3–7 May — iOS polish + full test (Thu 6 May Ascension: off)

- [ ] **Mon 3 May** — French translations complete, in-app language picker, localized error codes (12.4).
- [ ] **Tue 4 May** — Responsive: split view, iPad, Dynamic Type, dark mode; `ios.yml` (12.6, 4.8).
- [ ] **Wed 5 May** — Full manual end-to-end run (14.2); every bug becomes an issue.
- [ ] **Fri 7 May** — Catch-up day (bug fixing if needed).

### Week 18 · 10–14 May — fixes + BASDO3 docs

- [ ] **Mon 10 May** — Fix the end-to-end bugs.
- [ ] **Tue 11 May** — Backup cron + restore test on the server; check audit log (5.10).
- [ ] **Wed 12 May** — BASDO3 documentation chapters 1–7 (15.1).
- [ ] **Thu 13 May** — BASDO3 documentation chapters 8–13.
- [ ] **Fri 14 May** — Catch-up day.

### Week 19 · 18–21 May — recordings (Mon 17 May Whit Monday: off)

- [ ] **Tue 18 May** — Record the BASDO3 screencast (14.4).
- [ ] **Wed 19 May** — MOBAP documentation + video (12.8).
- [ ] **Thu 20 May** — JAVA3 and FUWEB docs final; root README (15.3, 15.5).
- [ ] **Fri 21 May** — Catch-up day.

### Week 20 · 24–28 May — ship

- [ ] **Mon 24 May** — Overall demo video with the Node → Spring swap; export all PDFs.
- [ ] **Tue 25 May** — Release checklist, `v1.0.0` tag, GitHub Release with APK, desktop image and PDFs (15.6).
- [ ] **Wed 26 May** — **Submit on Moodle** for all four courses, with links.
- [ ] **Thu 27 May** — Empty on purpose.
- [ ] **Fri 28 May** — Deadline (assumed). Empty on purpose.

## 17. The lazy plan: what you can delay and what you can't

You can skip roughly one day in four and still finish, because the 18 catch-up Fridays and the 2 empty days before the deadline add up to 20 spare days. What matters is **which** tasks you skip: the database and the OpenAPI spec block everything after them, while docs, polish and optional features only block themselves.

### 17.1 Rules for skipping without panic

1. Skipped a Mon–Thu task? Do it on that week's Friday. That is what Fridays are for.
2. Skipped two in one week? Move the less blocking one (see 17.2) to the next free Friday and leave the rest of the calendar alone.
3. Never skip two **blockers** in a row. One missed blocker costs a day; two missed blockers cost a week, because everything after them waits.
4. Holidays are off by design. If you feel like working in a break, do a "safe to delay" task, never start a new component.
5. Once a week (Friday is good), look at the board and be honest: how many days behind? More than 5 → start cutting from 17.3.

### 17.2 Delay map

| Task | Delay it? | Latest safe date | Why |
| --- | --- | --- | --- |
| Framework approval messages | **Never** | 8 Dec | A "no" in March forces a rewrite |
| CDM + PDM + teacher validation | **Never** | 22 Jan | Graded checkpoint; schema depends on it |
| OpenAPI spec (first full draft) | **Never** | 17 Dec (8 Jan at worst) | Both APIs and all clients are built against it |
| Schema + core procedures | **No** | 4 Feb | Both APIs call only procedures |
| Node API | **No** | 9 Mar | Web client, contract tests, demos need a live API |
| GitHub Actions workflows | A bit | Add each one with its component | They are cheap to add and catch bugs early; late CI = late surprises |
| Repo settings, rulesets, Project board | Yes | Any Friday | Nice process, nothing depends on it |
| Spring API | A bit | 26 Mar | Needed before JAVA3 clients are demoed against it; Node unblocks clients meanwhile |
| Contract tests | A bit | 26 Mar | Proves interchangeability; needed before both APIs are "done" |
| MOBAP mock-ups | Ask the teacher | 15 Mar (assumed) | Often has its own early due date |
| Web frontend | A bit | 16 Apr | Large; start no later than mid-March |
| Desktop app | Yes | 23 Apr | Simplest client, reuses web logic |
| Android app | A bit | 30 Apr | Needs emulator time and debugging |
| iOS app | A bit | 7 May | Needs a Mac; book it early |
| First deploy to server | A bit | 26 Mar | Server surprises (ports, firewall) take time |
| Backup cron + restore test | Yes | 14 May | Small, but it's a BASDO3 doc chapter |
| Docs (all courses) | Yes | 21 May | Assembling, as long as you saved screenshots along the way |
| Videos and screencast | Yes | 24 May | Record after the code is stable |
| SSE real-time upgrade, packaging with jpackage, extra tests | **Skip freely** | — | Optional extras |

### 17.3 If you fall far behind: cut in this order

1. SSE upgrade and anything marked optional in the brief (removing participants, locking the room).
2. Overall demo video (keep the BASDO3 screencast and MOBAP video, they are required).
3. Frontend unit tests (keep API, SQL and contract tests).
4. Desktop polish: plain JavaFX controls, no custom CSS.
5. Organiser features on mobile: if forced, phones can be participant-first, but the brief says all features in every frontend, so ask the teacher before cutting this.

Never cut: JWT auth, stored-procedure-only DB access, public API docs, the required documentation chapters, or interchangeability. Those are spelled out in the brief and graded directly.

### 17.4 Two-minute anti-laziness tricks

- Open the repo and run `git status`. Starting is the hard part.
- Do only the first checkbox of the day's task, then decide.
- Commit something every working day, even a README fix. A green contribution graph is oddly motivating, and teachers read commit history.
