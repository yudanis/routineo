# Plan: Telegram Doctor Appointment Workflow (POC)

## Context

Routineo currently contains only a scaffold: workflows `01`–`06` are empty placeholders for WhatsApp, and PostgreSQL has `appointments`, `conversation_state`, and `escalations` tables keyed by `phone`.

The goal of this POC is to receive messages from Telegram and let a patient book a doctor appointment conversationally. WhatsApp will replace Telegram later, so the core logic must be channel-agnostic from day one and only the channel adapters should change.

## Decisions

| Topic | Decision |
|---|---|
| Channel for POC | Telegram |
| Future channel | WhatsApp (same core workflow) |
| Intent classification | Deterministic keyword/button flow first; optional OpenAI classifier when `OPENAI_API_KEY` is configured, with fallback on timeout/error |
| Language | Bilingual English / Indonesian, with a simple language toggle (`/lang en`, `/lang id`) and detection hint from message text |
| Slot data | Seeded PostgreSQL tables for doctors and availability slots |
| Human handoff | Log escalation row, notify staff Telegram chat, tell the user a human will follow up |
| Emergency handling | Keyword filter takes precedence over everything; never route to booking |

## Target Architecture

```
[Telegram Adapter]                         [Core Workflow — reusable later]                [Outbound Adapter]
Telegram Trigger
  → Normalize to canonical msg  ──►  Emergency filter
  { channel:"telegram",             → Dedupe / load state (channel, chat_id)
    chat_id, user_name,             → Intent router
    text, message_id, update_id }   → Booking state machine
                                    → Persist (appointments, state, logs)
                                    → Build canonical reply
                                      { channel, chat_id, text, buttons }
                                          ──► Switch on channel
                                                ├─ telegram → Telegram Send Message
                                                └─ whatsapp → (later) WhatsApp Send
```

### Telegram-specific pieces (POC)
- Telegram Trigger node + bot token credential
- Normalize node: `chat_id` = `message.chat.id`, name = `from.first_name` / `username`, text = `message.text`, dedupe key = `update_id`
- Outbound Telegram Send Message node with inline keyboard buttons for specialties, dates, times, and confirmation
- Optional script/command to register the Telegram webhook

### Channel-neutral pieces (reusable for WhatsApp)
- Canonical inbound envelope:
  `{ channel, chat_id, user_name, text, message_id, update_id, locale, raw }`
- Canonical outbound envelope:
  `{ channel, chat_id, text, buttons: [{ id, label }] }`
- All state, booking, intent, emergency, off-topic, and escalation logic
- Reply buttons rendered as Telegram inline keyboards now, and as WhatsApp interactive buttons or numbered text later
- DB state keyed by `(channel, chat_id)` instead of `phone`

### Later WhatsApp swap (no core rewrite)
1. Add WhatsApp webhook trigger and a normalize node (`chat_id` = phone number).
2. Add a WhatsApp send branch to the outbound channel Switch.
3. Reuse the exact booking/state/router logic.
4. Map `chat_id` to the phone number; keep `phone` as an alias or derive it from `chat_id`.

## Workflow Steps (07-telegram-appointment)

1. **Telegram Trigger** receives a message update.
2. **Normalize** creates the canonical envelope; ignore non-text/edited messages with a polite fallback.
3. **Idempotency check** against `processed_updates` so Telegram retries never create duplicate appointments.
4. **Load conversation state** from `conversation_state` by `(channel, chat_id)`.
5. **Emergency keyword filter** (e.g. chest pain, can't breathe, severe bleeding, unconscious):
   - Reply with emergency instructions (call local emergency number, go to nearest ER).
   - Log an escalation and notify staff.
   - Stop — never continue to booking.
6. **Intent router**
   - Active booking state → continue slot-filling step.
   - New booking intent (`/book`, "book appointment", "mau daftar", etc.) → start booking.
   - Greeting → short welcome + booking nudge.
   - Clinic FAQ (hours, address, price, parking) → answer from static KB, then steer back to booking.
   - Human requested (`/human`) → escalate.
   - Off-topic → scope guard handler (below).
7. **Booking state machine** (deterministic):
   `idle → choose_specialty → choose_doctor (optional) → choose_date → choose_time → patient_name → confirm → done`
   - Use inline buttons/quick replies for specialty, doctor, date, time.
   - Free text only for name/complaint (if collected).
   - Validate date is in the future, within clinic hours, and slot is still free; re-prompt on invalid input.
   - AI may extract intent/entities from messy text, but DB writes are always rule-validated.
   - On confirmation: insert into `appointments`, mark slot booked, reset state to `idle`.
8. **Commands**: `/book`, `/cancel`, `/reschedule`, `/status`, `/lang en|id`, `/human`.
9. **Outbound channel Switch** renders the canonical reply; Telegram adapter sends text + inline keyboard.
10. **Error Trigger** ensures failures send a fallback reply and escalate rather than failing silently.

## Off-Topic / Non-Appointment Handling

Standard production-bot behavior, in order:

1. **Classify first, don't assume.** Intents: `book_appointment`, `reschedule_cancel`, `clinic_faq`, `greeting`, `emergency`, `human_handoff`, `off_topic`.
2. **Emergency overrides everything.** Red-flag symptoms never route to booking; send emergency instructions and escalate immediately.
3. **Greetings / small talk** get a short friendly reply plus a booking nudge ("Hi! I can help you book a doctor appointment. Would you like to see available slots?").
4. **Clinic FAQ** (hours, address, price, parking) answered from a small static KB, then steer back to booking. The bot never improvises medical advice or pricing.
5. **Clearly off-topic messages** (weather, coding, diagnosis requests, unrelated chit-chat):
   - Polite scope boundary: "I can only help with clinic appointments and basic clinic info."
   - Offer two useful escapes: book an appointment, or talk to a human.
   - **Two-strike rule**: first off-topic message = redirect; second = trigger human handoff instead of looping.
   - Log off-topic messages for review; optionally rate-limit repeated abuse.
6. **No medical advice, ever.** Symptom questions get "I can't give medical advice, but I can book you with a doctor" (plus the emergency path when red flags appear).
7. **Always keep a human escape hatch** (`/human` command, button, or after N failed turns): create an `escalations` row, notify staff on Telegram, tell the user someone will follow up.
8. **Never fail silently.** If AI is unavailable/times out, fall back to the deterministic keyword/button flow; if that fails, send a generic apology and escalate.
9. **Bilingual replies**: store default locale per chat (`/lang`), with simple detection from obvious English/Indonesian keywords; fall back to English.

## Data Model Changes

- `appointments`: add `channel`, `chat_id`, `doctor`, `specialty`, `symptoms`; keep `phone` nullable or derive from `chat_id`.
- `conversation_state`: key by `(channel, chat_id)`; store `step`, `specialty`, `doctor`, `appointment_date`, `appointment_time`, `locale`, `off_topic_count`, `failed_attempts`, `updated_at`.
- `doctors`: id, name, specialty, active.
- `slots` (or generated availability): doctor_id, date, time, status (`available` / `booked`).
- `escalations`: add `channel`, `chat_id`.
- `messages`: log of inbound/outbound messages for audit and review.
- `processed_updates`: dedupe table keyed by channel + update id.

Seed data: a few specialties (General Practitioner, Dentist, Pediatrician), corresponding doctors, and weekday slots (e.g. 09:00–17:00).

## Files to Add / Change

- `workflows/07-telegram-appointment.json` — POC workflow with canonical envelope and clearly separated adapter/core sections (inline now; can be split into a shared core sub-workflow later if WhatsApp needs it).
- `database/init.sql` — new tables/columns/seed data (or a separate migration file).
- `docs/architecture.md` — Telegram flow, off-topic policy, WhatsApp migration note.
- `docker-compose.yml` / `.env.example` — ensure credentials/config needed for n8n Postgres access and Telegram bot token are documented (actual credentials configured in n8n UI).
- Optional: `scripts/set-telegram-webhook.sh`.

## Testing Plan

- Happy path: "I want to book a dentist" → full booking → row in `appointments`, state reset.
- Bilingual path: Indonesian user completes booking in Indonesian.
- Invalid input: past date, malformed date, taken slot → re-prompt.
- Emergency keyword → emergency reply + escalation, no booking.
- Off-topic once → scope redirect; twice → human handoff.
- `/human` at any step → escalation.
- Duplicate Telegram update → no duplicate appointment.
- OpenAI unavailable/invalid key → deterministic flow still works.
- Unsupported message type (sticker, photo) → polite text fallback.

## Open Items

- Staff Telegram chat ID for escalation notifications (use `TELEGRAM_CHAT_ID` from env).
- Clinic FAQ content (hours, address, pricing, parking) to seed.
- Exact emergency wording/local emergency number.
- Whether to collect a brief complaint/symptom note during booking.
