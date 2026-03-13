# Autonomous Career Agent — Product Requirements Document
**Version 1.0 · MVP · Single-User Web App (Mobile-First)**

| Field | Value |
|---|---|
| Document Status | Draft — Approved for Development |
| Last Updated | June 2025 |
| Scope | Single-User Web App (Mobile-First) |
| Author | Confidential |

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [Goals & Success Metrics](#2-goals--success-metrics)
3. [Technology Architecture](#3-technology-architecture)
4. [Functional Requirements](#4-functional-requirements)
5. [Non-Functional Requirements](#5-non-functional-requirements)
6. [Database Schema](#6-database-schema)
7. [Feature Priority Matrix](#7-feature-priority-matrix)
8. [API Route Specification](#8-api-route-specification)
9. [Environment Variables](#9-environment-variables)
10. [V1 Out of Scope](#10-v1-out-of-scope)
11. [Recommended Build Sequence](#11-recommended-build-sequence)
12. [Open Questions](#12-open-questions)

---

## 1. Executive Summary

The **Autonomous Career Agent (V1)** is a zero-infrastructure-cost, single-user web application that fully automates the job search and outreach pipeline. Built on a mobile-first, web-based architecture, it eliminates the manual overhead of job hunting by chaining AI-driven profile analysis, intelligent job matching, contact enrichment, and personalized outreach into one seamless workflow requiring only a final human approval click.

This document defines all functional and non-functional requirements for the V1 MVP — a usable, deployable product that one user can run entirely from a mobile browser at zero operational cost.

> **Problem Statement**
>
> Skilled professionals waste 10–15 hours per week on repetitive job application tasks: searching boards, tailoring resumes, researching hiring managers, and composing cold outreach emails. This effort is largely unscalable and yields diminishing returns due to generic, low-personalization applications.
>
> The Autonomous Career Agent compresses this entire workflow into a single approval action, applying AI at every stage to maximize signal and personalization while protecting the user's email deliverability.

---

## 2. Goals & Success Metrics

### 2.1 V1 Goals

- Deliver a fully functional end-to-end pipeline: upload resume → match jobs → generate assets → send application.
- Operate entirely within free-tier infrastructure limits with zero monthly fixed cost.
- Process and qualify job matches with >85% relevance threshold automatically, requiring no manual search by the user.
- Generate hyper-personalized, deliverable outreach emails using the user's own authenticated Gmail account.
- Provide a clean, mobile-optimized dashboard UI accessible from any modern smartphone browser.

### 2.2 Key Success Metrics

| Metric | V1 Target | Measurement Method |
|---|---|---|
| Onboarding Completion Rate | 100% (single user) | Supabase profile row created |
| Job Match Pipeline Latency | < 5 min per run | Axiom edge logs, end-to-end timing |
| Match Quality (user-rated) | >80% accepted on review | Approve vs. Dismiss ratio in dashboard |
| Email Deliverability | 0 bounce / spam flags | Native Gmail sent folder confirmation |
| Monthly Infrastructure Cost | $0 – $5 max (Apify only) | Monthly billing dashboard review |

---

## 3. Technology Architecture

### 3.1 Core Stack

The V1 architecture is intentionally minimal: fully managed, serverless, and free-tier-dependent. No Docker containers, no VPS management, and no self-hosted infrastructure.

| Layer | Technology | V1 Justification |
|---|---|---|
| Frontend & Hosting | Next.js App Router + Vercel Free | Server components, API routes, and edge functions in one framework; Vercel free tier handles all hosting |
| Authentication | NextAuth.js (Google OAuth) | Handles Google OAuth 2.0 + `gmail.send` scope; stores refresh tokens securely for background dispatch |
| Database | Supabase PostgreSQL (Free) | Managed Postgres with pgvector extension; handles both relational job data and vector embeddings in one service |
| Vector Store | Supabase pgvector | Native cosine similarity search within Postgres; eliminates need for a separate vector DB like Pinecone |
| LLM & Embeddings | Google Gemini 2.5 Flash API | Free-tier access; handles resume parsing, question generation, job scoring, and email drafting |
| Job Scraping | Apify (`webscrap18/job-scraper`) | Offloads long-running scrape jobs to Apify's cloud; prevents Vercel serverless timeout (10s limit) |
| Contact Enrichment | Apollo.io API (Free Tier) | Retrieves verified decision-maker email addresses by company + title; 50 exports/month on free tier |
| Resume Rendering | html2pdf.js (Client-Side) | Zero-server-cost PDF generation; runs in-browser, no Lambda or headless Chrome required |
| Observability | Axiom + LangSmith | Axiom captures Vercel edge logs; LangSmith traces all LLM calls for debugging and prompt optimization |

### 3.2 End-to-End Pipeline Flow

```
① User uploads PDF resume
        ↓
   Next.js API → Gemini extracts structured JSON

② Gemini generates 3 STAR-framework voice questions
        ↓
   Web Speech API transcribes answers

③ JSON + transcript merged
        ↓
   Gemini embedding → stored in Supabase Profiles table

④ Cron / manual trigger
        ↓
   Apify actor runs (Naukri, LinkedIn, Glassdoor) → webhook → Supabase Jobs_Raw

⑤ Background function: new job row
        ↓
   Gemini embed → pgvector cosine similarity against profile

⑥ Score ≥85% jobs
        ↓
   Apollo.io contact lookup → Gemini drafts personalized 3-paragraph email

⑦ Gemini outputs tailored resume JSON subset
        ↓
   Injected into HTML template client-side

⑧ User reviews card in dashboard → clicks Approve
        ↓
   html2pdf.js renders PDF → Gmail API sends from user's outbox
```

---

## 4. Functional Requirements

### 4.1 Authentication & Session Management

#### FR-AUTH-01: Google OAuth Login
- Users must authenticate via Google Sign-In (NextAuth.js Google Provider).
- OAuth scope must explicitly request `gmail.send` in addition to standard profile scopes.
- Refresh token must be persisted securely in the Supabase session record for background email dispatch.
- Session must remain valid for 30 days with silent token refresh; user should not be re-prompted unless revocation occurs.

#### FR-AUTH-02: Scope Consent UI
- A pre-login informational screen must clearly explain the `gmail.send` permission — what it allows and what it does not (read inbox, delete mail).
- Users must confirm understanding before proceeding to the Google consent screen.

#### FR-AUTH-03: Session State on Mobile
- Session must persist across browser tab closures on mobile (use secure cookie, not `sessionStorage`).
- Dashboard must be accessible without re-authentication on each visit within the 30-day window.

---

### 4.2 Onboarding & Profile Setup

#### FR-PROFILE-01: Resume PDF Upload
- The onboarding UI must present a large, tap-friendly file upload zone (min 80px height on mobile).
- Accepted file type: PDF only. Max file size: 10MB. Client-side validation before upload.
- Upon upload, the file is sent to a Next.js API route which extracts raw text and passes it to Gemini 2.5 Flash for structured parsing.
- Gemini must return a validated JSON object conforming to the following schema:
  ```json
  {
    "name": "string",
    "contact_email": "string",
    "summary": "string",
    "experience": [
      { "title": "", "company": "", "start_date": "", "end_date": "", "bullets": [] }
    ],
    "education": [
      { "degree": "", "institution": "", "year": "" }
    ],
    "skills": [],
    "tools": []
  }
  ```
- If parsing fails or returns malformed JSON, a user-facing error must appear with a retry option.

#### FR-PROFILE-02: STAR-Framework Voice Prompting
- After successful resume parse, Gemini analyzes the extracted JSON and generates exactly **3 contextual follow-up questions** designed to surface narrative gaps (quantified impact, leadership instances, failure-and-recovery stories).
- Questions are displayed sequentially as full-screen mobile cards — one question per screen.
- Each card has a microphone button activating the browser-native Web Speech API (`webkitSpeechRecognition` / `SpeechRecognition`).
- Live transcription must display character-by-character in a text area below the mic button.
- Users can manually edit the transcribed text before confirming.
- A **text-only fallback input** must be available for browsers or devices that block microphone access.

#### FR-PROFILE-03: Profile Vectorization & Storage
- After all 3 answers are confirmed, the system merges the parsed resume JSON and the 3 transcribed answers into a single master text block.
- This block is passed to the Gemini `text-embedding-004` model to produce a high-dimensional vector embedding.
- The embedding vector and the structured JSON are both stored in the Supabase `profiles` table under the authenticated user's ID.
- If a profile already exists for the user, the onboarding flow must offer the option to update or re-run from scratch.

---

### 4.3 Job Ingestion — Apify Integration

#### FR-SCRAPE-01: Apify Actor Invocation
- A Next.js API route (`/api/scrape/trigger`) invokes the `webscrap18/job-scraper` Apify actor via the Apify REST API.
- This route must be protected — accessible only when the user's session cookie is valid.
- May be triggered manually from the dashboard (Refresh Jobs button) or by a Vercel Cron Job scheduled for daily execution.

#### FR-SCRAPE-02: Default Actor Configuration
Default search parameters stored as environment variables:

| Parameter | Default Value |
|---|---|
| Search Terms | `"AI Automation Specialist"`, `"Automation Lead"`, `"AI Engineer"`, `"RPA Developer"` |
| Locations | `"Kolkata, West Bengal, IN"`, `"Mumbai, India"`, `"Bangalore, India"`, `"Remote"` |
| Target Boards | Naukri, LinkedIn, Glassdoor, Indeed |
| Max Results per Board | 25 (via `APIFY_MAX_RESULTS` env var) |

#### FR-SCRAPE-03: Webhook Processing & Storage
- The Apify actor POSTs results to webhook endpoint `/api/scrape/webhook`.
- Webhook handler must validate the Apify secret header before processing.
- Each job is standardized and upserted into Supabase `jobs_raw` table.
- Duplicate detection uses composite key: `title + company + location`.

---

### 4.4 RAG Matching Engine

#### FR-MATCH-01: Triggered Embedding & Vector Search
- A Supabase Database Webhook fires each time a new row is inserted into `jobs_raw` with `status = 'unprocessed'`.
- The handler embeds the job's full description text using the Gemini embedding model.
- A pgvector cosine similarity query runs this job embedding against the user's master profile embedding.
- Jobs with cosine similarity below `0.75` (configurable via `MATCH_VECTOR_THRESHOLD`) are marked `status = 'rejected_vector'` — excluded from further processing to conserve API quota.

#### FR-MATCH-02: LLM Semantic Scoring
- Jobs passing the vector threshold are batched (max 10 per Gemini call) and passed to Gemini 2.5 Flash for semantic evaluation.
- Gemini returns a strict JSON array — one object per job:
  ```json
  [
    {
      "job_id": "uuid",
      "match_score": 92,
      "justification": "2-sentence summary",
      "matched_skills": ["skill1", "skill2"]
    }
  ]
  ```
- `match_score < 85` → marked `status = 'rejected_llm'`
- `match_score >= 85` → marked `status = 'qualified'` → passed to enrichment pipeline

---

### 4.5 Contact Enrichment & Asset Generation

#### FR-ENRICH-01: Apollo.io Hiring Manager Lookup
- For each qualified job, the system calls the Apollo.io People Search API using `company_name`.
- Query filters by target titles (configurable via env var):
  - Default: `"Engineering Manager"`, `"VP of Engineering"`, `"Talent Acquisition"`, `"Technical Recruiter"`, `"Head of People"`
- First verified email result is selected and stored.
- If no verified email is found, the card is flagged **"No Contact Found"** — user can choose to send to a generic company email or dismiss.

#### FR-ENRICH-02: AI Email Drafting
Gemini 2.5 Flash generates a personalized cold email using:
- User's master profile JSON (relevant skills, experience summary)
- Job record (title, company, description)
- Contact name and title from Apollo
- Matched skills array from the scoring step

Email structure:
- **Paragraph 1 — Hook:** Reference the company's context and the specific role
- **Paragraph 2 — Value Proposition:** Map 2–3 specific matched skills to the job's stated requirements
- **Paragraph 3 — CTA:** Request a 15-minute call; include the user's availability signal

Subject line generated separately and stored as `email_subject`.

#### FR-ENRICH-03: Tailored Resume JSON Generation
- Concurrently with email drafting, Gemini generates a JSON subset of the user's most relevant experience bullets, skills, and tools — tailored specifically to the job description.
- Must conform to the fixed resume template schema consumed by the client-side HTML/CSS template.
- Stored in the job record under `tailored_resume_json`.

---

### 4.6 Mobile Execution Dashboard

#### FR-DASH-01: Job Cards Queue
- Vertically scrollable list of job cards, sorted by `match_score` descending.
- Each card displays within the mobile viewport without horizontal scroll:
  - Job title and company name (prominent, large text)
  - Match score as a color-coded badge (85–94: blue, 95–100: green)
  - 2-sentence justification summary
  - Matched skills as pill badges (max 4 displayed, +N overflow)
  - Contact name and title (if found)
  - Expand toggle to reveal the full email draft

#### FR-DASH-02: Email Preview & Editing
- Tapping the expand toggle reveals the full email draft in an editable rich-text field.
- Subject line is editable above the body.
- A **View Resume** link opens a modal sheet with the rendered HTML resume preview.

#### FR-DASH-03: Approve & Dispatch Action
- Prominent **Approve & Send** button (full width on mobile, minimum 56px height).
- On tap:
  1. `html2pdf.js` silently renders the tailored HTML resume to a PDF Blob in memory (no new tab)
  2. PDF Blob is base64-encoded and included in the payload to `/api/email/dispatch`
  3. Dispatch route constructs a MIME-compliant multipart email with PDF as attachment
  4. Gmail API call is made using the stored OAuth refresh token
- **On success:** card moves to Sent section with sent timestamp
- **On failure:** error toast shown; card remains in queue; retry available

#### FR-DASH-04: Dismiss Action
- Swipe-left or tap dismiss icon on any card.
- Job marked `status = 'dismissed'` in Supabase and moved to hidden Dismissed tab.
- No additional API calls consumed on dismiss.

#### FR-DASH-05: Manual Scrape Trigger
- **Refresh Jobs** button in dashboard header triggers `/api/scrape/trigger`.
- Loading indicator and status message displayed: *"Fetching new jobs… this takes 1–2 minutes"*
- Dashboard auto-refreshes once the Apify webhook completes and new qualified jobs appear.

---

## 5. Non-Functional Requirements

| Category | Requirement |
|---|---|
| **Mobile UX** | All UI must render correctly at 375px viewport width (iPhone SE). Touch targets must meet 44px minimum. No horizontal scrolling permitted. Bottom navigation bar for tab switching. |
| **Performance** | Dashboard initial load <2 seconds (LCP). PDF generation in browser <3 seconds. All Gemini LLM calls with >5s expected latency must show a loading state with progress text. |
| **Deliverability** | All outbound email must route through the user's personal Gmail SMTP via the Gmail API using their stored OAuth token. No shared SMTP relay, no Mailgun, no SendGrid. Ensures native From address, SPF/DKIM alignment, and full inbox deliverability. |
| **API Quota Guarding** | Apollo.io enrichment runs only on jobs passing the 85% LLM threshold. Gemini LLM scoring runs only on jobs passing the 0.75 vector similarity threshold. Two-gate filter ensures expensive calls are made only for highly relevant results. |
| **Security** | All API keys stored as Vercel environment variables (never in client code). OAuth refresh token stored encrypted in Supabase. Webhook endpoints validated with signed secret headers. Supabase Row-Level Security (RLS) enforced on all tables. |
| **Error Handling** | All API routes return structured JSON error responses. Client handles: Apify timeout, Gemini rate limit, Apollo quota exceeded, Gmail auth revocation. No unhandled promise rejections. |
| **Browser Support** | Chrome for Android (primary), Safari iOS (secondary). Voice transcription gracefully degrades with text fallback. PDF generation tested in both targets. |

---

## 6. Database Schema

### Required Extensions
```sql
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
```

### Table: `profiles`

| Column | Type | Description |
|---|---|---|
| `id` | `uuid` PK | Maps 1:1 to NextAuth user ID |
| `email` | `text` | User's Gmail address |
| `resume_json` | `jsonb` | Structured parsed resume from Gemini |
| `voice_answers` | `jsonb` | Array of 3 STAR-framework transcribed answers |
| `master_embedding` | `vector(768)` | Full profile embedding from Gemini text-embedding-004 |
| `created_at` | `timestamptz` | Profile creation timestamp |
| `updated_at` | `timestamptz` | Last re-vectorization timestamp |

### Table: `jobs_raw`

| Column | Type | Description |
|---|---|---|
| `id` | `uuid` PK | Auto-generated job ID |
| `title` | `text` | Job title as scraped |
| `company` | `text` | Company name |
| `location` | `text` | Job location or `"Remote"` |
| `description` | `text` | Full job description text |
| `source_url` | `text` | Original job posting URL |
| `source_board` | `text` | Origin platform (`naukri`, `linkedin`, `glassdoor`) |
| `scraped_at` | `timestamptz` | When Apify ingested this job |
| `status` | `text` | Enum: `unprocessed` \| `rejected_vector` \| `rejected_llm` \| `qualified` \| `dismissed` \| `sent` |

### Table: `jobs_qualified`

| Column | Type | Description |
|---|---|---|
| `id` | `uuid` PK | Auto-generated |
| `job_id` | `uuid` FK | References `jobs_raw.id` |
| `match_score` | `integer` | Gemini LLM match score 0–100 |
| `justification` | `text` | 2-sentence Gemini justification |
| `matched_skills` | `text[]` | Array of matched skill strings |
| `contact_name` | `text` | Apollo.io decision-maker name |
| `contact_title` | `text` | Apollo.io contact title |
| `contact_email` | `text` | Apollo.io verified email (nullable) |
| `email_subject` | `text` | Gemini-generated email subject line |
| `email_draft` | `text` | Full 3-paragraph Gemini email body |
| `tailored_resume_json` | `jsonb` | Gemini-tailored resume bullet subset |
| `sent_at` | `timestamptz` | Gmail dispatch timestamp (nullable) |

---

## 7. Feature Priority Matrix

| ID | Feature | Priority | Owner / Layer | V1 Scope |
|---|---|---|---|---|
| F01 | Google OAuth + `gmail.send` scope | P0 | NextAuth.js / Auth | Must Have |
| F02 | PDF resume upload + Gemini parse | P0 | Next.js API / Gemini | Must Have |
| F03 | STAR voice questions + transcription | P0 | Gemini / Web Speech API | Must Have |
| F04 | Profile vectorization + Supabase store | P0 | Gemini Embeddings / Supabase | Must Have |
| F05 | Apify actor trigger + webhook ingestion | P0 | Apify / Next.js API | Must Have |
| F06 | pgvector cosine similarity matching | P0 | Supabase pgvector | Must Have |
| F07 | Gemini LLM semantic scoring (0–100) | P0 | Gemini 2.5 Flash | Must Have |
| F08 | Apollo.io contact enrichment | P1 | Apollo.io API | Must Have |
| F09 | Gemini cold email + subject generation | P0 | Gemini 2.5 Flash | Must Have |
| F10 | Tailored resume JSON generation | P1 | Gemini 2.5 Flash | Must Have |
| F11 | Mobile dashboard job cards UI | P0 | Next.js Frontend | Must Have |
| F12 | Editable email preview in card | P1 | Next.js Frontend | Must Have |
| F13 | Client-side PDF render (html2pdf.js) | P0 | Browser / html2pdf.js | Must Have |
| F14 | Gmail API dispatch with PDF attachment | P0 | Gmail API / Next.js | Must Have |
| F15 | Vercel Cron daily scrape trigger | P1 | Vercel Cron | Must Have |
| F16 | Axiom + LangSmith observability | P2 | Axiom / LangSmith | Nice to Have |
| F17 | Dismissed jobs tab | P2 | Next.js Frontend | Nice to Have |
| F18 | Profile re-upload / update flow | P2 | Next.js API / Supabase | Nice to Have |

---

## 8. API Route Specification

| Route | Method | Description |
|---|---|---|
| `/api/auth/[...nextauth]` | GET/POST | NextAuth.js catch-all handler; manages Google OAuth flow and session cookies |
| `/api/profile/create` | POST | Receives PDF text, calls Gemini to parse JSON, generates embedding, stores in Supabase `profiles` |
| `/api/profile/questions` | POST | Receives resume JSON, calls Gemini to generate 3 STAR-framework contextual questions |
| `/api/profile/finalize` | POST | Receives 3 voice answers, merges with resume JSON, generates master embedding, finalizes profile |
| `/api/scrape/trigger` | POST | Authenticated; invokes Apify `webscrap18/job-scraper` actor via REST API |
| `/api/scrape/webhook` | POST | Apify webhook receiver; validates secret, standardizes payload, upserts to `jobs_raw` |
| `/api/match/run` | POST | Manual trigger for matching pipeline; embeds unprocessed jobs and runs pgvector search |
| `/api/enrich/[jobId]` | POST | Runs Apollo lookup + Gemini email/resume generation for a specific qualified job |
| `/api/email/dispatch` | POST | Authenticated; constructs MIME email, attaches PDF, sends via Gmail API using stored token |
| `/api/jobs/queue` | GET | Returns paginated list of qualified jobs with all enrichment data for the dashboard |
| `/api/jobs/[jobId]/dismiss` | POST | Marks a job as dismissed in Supabase |

---

## 9. Environment Variables

All secrets stored as Vercel environment variables. No secrets in source code or `.env` files committed to version control.

| Variable | Purpose |
|---|---|
| `GOOGLE_CLIENT_ID` | OAuth 2.0 client ID from Google Cloud Console |
| `GOOGLE_CLIENT_SECRET` | OAuth 2.0 client secret |
| `NEXTAUTH_SECRET` | NextAuth.js JWT signing secret (random 32-char string) |
| `NEXTAUTH_URL` | Canonical deployment URL (e.g. `https://career-agent.vercel.app`) |
| `SUPABASE_URL` | Supabase project URL |
| `SUPABASE_ANON_KEY` | Supabase public anon key for client-side calls |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase service role key for server-side privileged operations |
| `GEMINI_API_KEY` | Google AI Studio Gemini API key |
| `APIFY_API_TOKEN` | Apify platform API token |
| `APIFY_ACTOR_ID` | Actor ID: `webscrap18/job-scraper` |
| `APIFY_WEBHOOK_SECRET` | Shared secret for validating Apify webhook POST requests |
| `APOLLO_API_KEY` | Apollo.io API key (free tier) |
| `APIFY_MAX_RESULTS` | Max results per board per run (default: `25`) |
| `MATCH_VECTOR_THRESHOLD` | Minimum cosine similarity to pass vector gate (default: `0.75`) |
| `MATCH_LLM_THRESHOLD` | Minimum LLM match score to qualify job (default: `85`) |

---

## 10. V1 Out of Scope

The following features are explicitly excluded from V1 to maintain build velocity and zero-cost constraints. Logged as V2 candidates.

- Multi-user support, team plans, or SaaS billing infrastructure
- Application tracking / ATS-style pipeline view (Kanban with interview stages)
- Follow-up email automation (scheduled reminders after initial outreach)
- Cover letter generation as a separate document (currently embedded in email body)
- LinkedIn direct message outreach (requires Puppeteer or LinkedIn API access)
- Resume template customization UI (V1 uses a fixed template)
- Slack or WhatsApp notification when new qualified jobs arrive
- Analytics dashboard (open rates, response rates, application volume charts)
- Admin tooling or any multi-profile management

---

## 11. Recommended Build Sequence

| Phase | Milestone | Deliverable |
|---|---|---|
| 1 | Database Foundation | Supabase project created, pgvector enabled, all 3 tables initialized with RLS policies |
| 2 | Auth & Session | NextAuth.js configured, Google OAuth working, `gmail.send` scope confirmed, refresh token stored |
| 3 | Onboarding Pipeline | Resume upload → Gemini parse → STAR questions → Voice transcription → Profile embedding → Supabase stored |
| 4 | Job Ingestion | Apify actor triggered via API, webhook validated, `jobs_raw` populated with standardized records |
| 5 | Matching Engine | pgvector cosine search working, Gemini scoring pipeline returning structured JSON, qualified jobs stored |
| 6 | Enrichment & Drafting | Apollo lookup, Gemini email draft + subject, tailored resume JSON — all stored in `jobs_qualified` |
| 7 | Mobile Dashboard | Job cards UI rendering on 375px viewport, email preview editable, Approve/Dismiss actions wired |
| 8 | Dispatch Pipeline | html2pdf.js PDF renders in background, Gmail API sends with attachment, `sent_at` timestamp recorded |
| 9 | Observability | Axiom logging active on Vercel, LangSmith tracing Gemini calls, cron job scheduled |

---

## 12. Open Questions

| # | Open Question | Decision Required From |
|---|---|---|
| Q1 | Should the Apify cron run daily at a fixed time or on-demand only for V1? | Product Owner — affects Apify credit burn rate vs. freshness of job queue |
| Q2 | Is the fixed HTML/CSS resume template approved, or should there be 2–3 templates at launch? | User / Design — V1 spec assumes single fixed template |
| Q3 | What is the target daily volume of outbound applications? (Apollo free tier = 50 verified exports/month) | User — sets expectation on Apollo quota ceiling (~1–2 applications/day) |
| Q4 | Should dismissed jobs be permanently hidden or recoverable within 30 days? | Product Owner — affects Supabase storage and UI complexity |
| Q5 | Is Kolkata + Remote the confirmed primary job market, or should search parameters be user-configurable in V1? | User — current spec hardcodes via env var; configurable UI is V2 |

---

*Confidential · Version 1.0 · Ready for Development*