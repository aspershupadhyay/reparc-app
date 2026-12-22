---
title: Product and data diagrams
status: active
owner: product-and-engineering
updated: 2026-12-22
---

# Product and data diagrams

Diagrams 1, 1a, 2 to 2d, and 4 show what the app does now. Diagram 3 shows sync, and diagram 6 shows store delivery; these parts are planned. Keep them aligned with the source chapters.

## 1. Main navigation

```mermaid
flowchart TD
    App[Open app] --> First{Setup done, or records exist?}
    First -->|No| Setup[Setup, diagram 1a]
    First -->|Yes| Home
    Setup --> Home[Home: week, next workout, today]
    App --> Workout[Workout]
    App --> Meal[Meal]
    App --> Analytics[Analytics]
    App --> Me[Me]
    Home -->|Start workout| Active[Live workout]
    Workout --> Plan[Plan: next workout and week]
    Workout --> Exercises[Exercises: body, search, list]
    Workout --> History[History: gym, runs, walks, rides]
    Plan --> Active
    Plan --> Also[Run, Walk, Ride, Plate calculator, My plans]
    Exercises --> Page[Exercise page]
    Active --> Done[End page, saved]
    Meal --> Add[Add food or plan the day]
    Analytics --> Views[Today, Training, Heart, Sleep, Food, Body]
    Views --> Metric[One metric, every day]
    Views --> How[How each number works]
    Views --> Sources[The records behind it]
    Me --> Health[Health]
    Me --> AI[AI connections]
    Me --> Controls[Backup, export, delete, privacy]
```

## 1a. Setup and the access page (handbook 3.15)

Nothing asks for a permission before the plan is saved. No system question opens without a tap on its row.

```mermaid
flowchart TD
    W[Welcome] -->|Skip for now| Home[Home]
    W -->|Load the first plate| Q[Seven questions, one plate for each]
    Q -->|Build my plan| Save[(One database transaction)]
    Save -->|Fails| Q
    Save -->|Saved| Need{Anything this phone can still allow?}
    Need -->|No| Ready[Your plan is ready]
    Need -->|Yes| Access[What may RepArc use?]
    Access -->|Tap on Sleep, heart and steps| H[System sheet: read types only]
    Access -->|Tap on Alerts when a rest ends| N[System question: notifications]
    H -->|Allowed or refused| Access
    N -->|Allowed or refused| Access
    Access -->|Continue, always possible| Ready
    Ready -->|Go to Home| Home
```

## 2. Workout session states

A session must not disappear when the app closes. Save each valid set locally.

```mermaid
stateDiagram-v2
    [*] --> Draft
    Draft --> Active: Start session
    Active --> Paused: Pause or leave app
    Paused --> Active: Continue session
    Active --> Finished: Finish session
    Paused --> Finished: Finish session
    Active --> Incomplete: Save incomplete
    Paused --> Incomplete: Save incomplete
    Finished --> Edited: Correct a record
    Incomplete --> Edited: Correct a record
    Edited --> [*]
```

## 2a. Guided workout flow (handbook 4.13)

With both **Run on its own** switches on (the default), no tap is needed after the first **Start**. Every time comes from Me → Times and voice.

```mermaid
flowchart LR
    Start([Start workout]) --> W1[Warm-up move 1]
    W1 -->|no rest| W2[Warm-up move 2 ... last]
    W2 --> WR[Rest after warm-up]
    WR --> S1[Set 1]
    S1 --> R1[Rest between sets]
    R1 --> S2[Set 2]
    S2 --> R2[Rest between sets]
    R2 --> S3[Set 3]
    S3 --> R3[Rest] --> Next[Next exercise: set 1, rest, set 2, rest, set 3]
    Next --> Done([Every set done: user finishes and saves])
```

## 2b. The live workout screen (handbook 4.15)

```mermaid
stateDiagram-v2
    [*] --> Ready: Start workout
    Ready --> Lifting: Start set (black screen)
    Lifting --> Resting: Set done, or the set time ends (lighter screen)
    Resting --> Lifting: Start next set, or the rest ends
    Lifting --> Finished: Last set done
    Resting --> Finished: Finish early, confirmed
    Finished --> [*]: Saved, then Back to Home
    Ready --> [*]: Leave with no done set, nothing saved
    note right of Resting
        The dials show the next weight and reps.
        A set that ended on its timer asks for reps here.
    end note
```

## 2c. GPS activity states (handbook 4.14)

GPS is on only while recording. Each resume starts a new segment, so no distance is counted across a pause.

```mermaid
stateDiagram-v2
    [*] --> Recording: Run, Walk, or Ride (location allowed)
    Recording --> Paused: Pause (GPS off)
    Paused --> Recording: Resume (new segment)
    Recording --> Finished: Finish and save
    Paused --> Finished: Finish and save
    Recording --> [*]: Discard
    Paused --> [*]: Discard
    Finished --> [*]: Delete
```

```mermaid
flowchart LR
    GPS[Phone GPS, about 1 fix a second] --> Buffer[Recorder buffer]
    Buffer -->|every 3 s| DB[(activity_points on the phone)]
    DB --> Track[track.dart: drop poor fixes and jumps, smooth, count]
    Track --> Screen[Recording screen and activity page]
    DB -->|Finish| Summary[(activities summary)]
    Summary -->|Write Workouts on| Health[Health Connect or Apple Health: workout of that kind]
    Tiles[MapTiler images, only with a key and after Show map] -.-> Screen
```

## 2d. Readiness and health data (handbook 6.4 and Section 9)

Health values are read when a page needs them. They are never saved, and sleep and heart data never go to an AI tool.

```mermaid
flowchart LR
    Store[Apple Health or Health Connect] -->|only allowed types, when needed| Memory[Memory, some minutes]
    Memory --> Signals
    Check[Morning check-in] --> DB[(Phone database)]
    Rated[Workouts and activities with a rating] --> DB
    DB --> Signals[Up to 5 signals, each against the user's own normal]
    Signals --> Rule{Unwell? Low signals?}
    Rule --> Advice[One sentence of advice, no score]
    Advice --> Today[Analytics, Today]
    Memory -.->|steps, distance, active energy, weight, only if shared| AI[AI tools]
```

## 3. Local-first record flow

```mermaid
flowchart LR
    User[User action] --> App[Flutter app]
    App --> Validate[Validate fields and units]
    Validate --> Local[(Local SQLite store)]
    Local --> Saved[Show saved state]
    Local -. If sync is enabled .-> Queue[Sync queue]
    Queue --> API[Account API]
    API --> Cloud[(PostgreSQL)]
    API --> Status[Show sync status]
    Local --> Export[User export]
    Local --> Delete[User delete]
```

A local save must finish before sync starts. An offline or failed sync must not block workout or meal entry.

## 4. MCP data paths (D-018, D-019)

Online, through the owner's own gateway:

```mermaid
sequenceDiagram
    actor User
    participant Client as AI app
    participant GW as Owner's gateway (Vercel)
    participant Redis as Upstash Redis
    participant Phone as Reparc on the phone
    Note over Phone,GW: User turns on online access (15 min to 2 h). Phone long-polls with the owner key.
    Client->>GW: POST /mcp (no token)
    GW-->>Client: 401 with resource metadata
    Client->>GW: Register, then open /oauth/authorize (PKCE S256)
    GW-->>User: Consent page shows a 4-letter code
    Phone->>GW: Owner lists sign-in requests
    User->>Phone: Approve when the code matches
    GW-->>Client: Code, then access and refresh tokens
    Client->>GW: tools/call with token
    GW->>Redis: Sealed call (AES-256-GCM, expires in 60 s)
    Phone->>GW: Poll
    GW->>Redis: Take sealed call
    GW-->>Phone: Call
    Phone->>Phone: Check arguments and the user's data switches
    Phone->>GW: Answer from local data
    GW->>Redis: Sealed answer (expires in 60 s)
    GW-->>Client: Tool result
```

On the same Wi-Fi:

```mermaid
sequenceDiagram
    participant Client as AI app on a computer
    participant Phone as Reparc MCP server on the phone
    Client->>Phone: POST http://<phone>:8765/mcp with Bearer key
    Phone->>Phone: Private address? No Origin? Key matches? Body small?
    Phone-->>Client: Tool result from local data
```

Plan proposals:

```mermaid
flowchart LR
    AI[AI app] -->|propose_workout_plan or propose_meal_plan| P[(ai_proposals: pending)]
    P --> Review[Review screen in Me and on Home]
    Review -->|Approve| Save[Plans or planned meals saved]
    Review -->|Decline| Drop[Nothing saved]
```

The AI app receives the answers it asks for. The app explains this before the user connects. Removing an app in Reparc stops its later requests at once. The gateway stores no records of the user. It keeps a log of the last 50 requests for up to 7 days, without arguments or answers (10.3).

## 5. Product lifecycle

```mermaid
flowchart LR
    Research[Research] --> Validate[Internal screen validation]
    Validate --> Foundation[Production foundation]
    Foundation --> Alpha[Private production alpha]
    Alpha --> Sync[Optional sync]
    Sync --> Health[Health access]
    Health --> MCP[MCP pilot]
    MCP --> Release[Public release]
    Release --> Operate[Support and updates]
    Operate --> Retire[Feature end-of-life]
```

A later stage can be skipped only when the product owner records the reason. Optional sync, health access, and MCP are not required for the first release.

## 6. Production release and update flow

GitHub starts a controlled release. The app gets update information from the store or a data-only release manifest. The store installs the app binary.

```mermaid
flowchart TD
    PR[Reviewed pull request] --> CI[Required CI checks]
    CI --> Tag[Protected release tag]
    Tag --> Build[Protected signed build]
    Build --> Test[Internal store testing track]
    Test --> Gate{Release gates pass?}
    Gate -->|No| Fix[Fix and run checks again]
    Fix --> PR
    Gate -->|Yes| Review[Store review and publish]
    Review --> Notice[In-app update notice]
    Review -. User opt-in .-> Push[Optional push notice]
    Notice --> Choice{Platform install flow}
    Push --> Choice
    Choice -->|Standard iPhone release| Store[Open App Store]
    Choice -->|Android from Play| Play[Google Play in-app update]
    Store --> User[User approves install]
    Play --> User
```

Do not send notices for a branch push or an unpublished store build. Do not install executable code from GitHub.

## AI context

- **Purpose:** Give humans and AI agents a shared view of major flows.
- **Source:** Follow the detailed rules in the linked feature chapters.
- **Rule:** Update a diagram when its source flow changes.
- **Rule:** Do not treat a diagram as evidence that code exists. Check the source chapter.
- **Rule:** Update releases follow the store flow in [Production readiness and app updates](16-production-and-app-updates.md).
- **Rule:** Keep local records available when remote services fail.
