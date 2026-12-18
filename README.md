# Routineo

AI-assisted workflow orchestration for routine customer interactions with seamless human handoff.

## Quick Start

### 1. Copy environment file

```bash
cp .env.example .env
```

### 2. Start services

```bash
docker compose up -d
```

### 3. Open n8n

* URL: http://localhost:5678
* User: admin
* Password: changeme

## Architecture

WhatsApp → n8n → Router → AI / Human → Notification

## Project Goals

* Reduce repetitive operational work
* Keep humans in control of important decisions
* Provide reliable fallback when AI is unavailable

