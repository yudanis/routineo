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

