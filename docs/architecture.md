# Architecture

## Message Flow

1. WhatsApp receives a customer message
2. n8n webhook captures the payload
3. Emergency keyword filter runs
4. Router determines:

   * Static reply
   * Booking flow
   * AI classification
   * Human escalation
5. Response is sent back to WhatsApp

## Reliability Principles

* Rule-based flows first
* AI is optional enhancement
* Human fallback is always available
* All important actions are persisted in PostgreSQL

## Telegram POC (Current)

The POC workflow is `workflows/07-telegram-appointment.json`:

1. Telegram Trigger receives a message.
2. Normalize converts it into the channel-neutral envelope.
3. Duplicate Telegram update IDs are ignored.
4. Emergency/off-topic/human-handoff handling runs before booking.
5. A deterministic text-menu state machine collects specialty, date, time, and patient name.
6. Postgres persists conversation state, appointments, slots, messages, and escalations.
7. Telegram Send Message sends the reply and optionally notifies staff on escalations.

The core nodes use only canonical `channel`, `chat_id`, and `reply` fields, so a WhatsApp adapter can be added later without rewriting booking logic. See `docs/telegram-appointment-plan.md` for the full plan and off-topic policy.

