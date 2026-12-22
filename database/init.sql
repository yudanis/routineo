-- Routineo schema (POC)
-- Safe to run on a fresh database. Existing deployments should apply
-- database/migrations/001_telegram_appointment.sql instead.

CREATE TABLE IF NOT EXISTS appointments (
  id SERIAL PRIMARY KEY,
  phone TEXT,
  patient_name TEXT,
  treatment TEXT,
  appointment_date DATE,
  appointment_time TEXT,
  status TEXT DEFAULT 'pending',
  created_at TIMESTAMP DEFAULT NOW()
);

ALTER TABLE appointments ADD COLUMN IF NOT EXISTS channel TEXT DEFAULT 'telegram';
ALTER TABLE appointments ADD COLUMN IF NOT EXISTS chat_id TEXT;
ALTER TABLE appointments ADD COLUMN IF NOT EXISTS doctor TEXT;
ALTER TABLE appointments ADD COLUMN IF NOT EXISTS specialty TEXT;
ALTER TABLE appointments ADD COLUMN IF NOT EXISTS symptoms TEXT;
ALTER TABLE appointments ADD COLUMN IF NOT EXISTS slot_id INTEGER;

CREATE UNIQUE INDEX IF NOT EXISTS appointments_slot_unique
  ON appointments (slot_id);

CREATE TABLE IF NOT EXISTS conversation_state (
  channel TEXT NOT NULL DEFAULT 'telegram',
  chat_id TEXT NOT NULL,
  step TEXT DEFAULT 'idle',
  specialty TEXT,
  slot_date DATE,
  slot_id INTEGER,
  patient_name TEXT,
  locale TEXT DEFAULT 'en',
  off_topic_count INTEGER DEFAULT 0,
  failed_attempts INTEGER DEFAULT 0,
  updated_at TIMESTAMP DEFAULT NOW(),
  PRIMARY KEY (channel, chat_id)
);

CREATE TABLE IF NOT EXISTS escalations (
  id SERIAL PRIMARY KEY,
  phone TEXT,
  message TEXT NOT NULL,
  reason TEXT,
  status TEXT DEFAULT 'open',
  created_at TIMESTAMP DEFAULT NOW()
);

ALTER TABLE escalations ADD COLUMN IF NOT EXISTS channel TEXT DEFAULT 'telegram';
ALTER TABLE escalations ADD COLUMN IF NOT EXISTS chat_id TEXT;

CREATE TABLE IF NOT EXISTS doctors (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  specialty TEXT NOT NULL,
  specialty_label TEXT NOT NULL,
  active BOOLEAN DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS doctor_slots (
  id SERIAL PRIMARY KEY,
  doctor_id INTEGER NOT NULL REFERENCES doctors(id) ON DELETE CASCADE,
  doctor_name TEXT NOT NULL,
  specialty TEXT NOT NULL,
  slot_date DATE NOT NULL,
  slot_time TEXT NOT NULL,
  status TEXT DEFAULT 'available',
  created_at TIMESTAMP DEFAULT NOW(),
  UNIQUE (doctor_id, slot_date, slot_time)
);

CREATE INDEX IF NOT EXISTS doctor_slots_lookup
  ON doctor_slots (specialty, slot_date, status);

CREATE TABLE IF NOT EXISTS processed_updates (
  channel TEXT NOT NULL,
  update_id TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT NOW(),
  PRIMARY KEY (channel, update_id)
);

CREATE TABLE IF NOT EXISTS messages (
  id SERIAL PRIMARY KEY,
  channel TEXT NOT NULL,
  chat_id TEXT NOT NULL,
  direction TEXT NOT NULL,
  text TEXT,
  created_at TIMESTAMP DEFAULT NOW()
);

INSERT INTO doctors (name, specialty, specialty_label, active) VALUES
  ('Dr. Sari Wulandari', 'general', 'General Practitioner', TRUE),
  ('Dr. Budi Santoso', 'general', 'General Practitioner', TRUE),
  ('Dr. Maya Putri', 'dentist', 'Dentist', TRUE),
  ('Dr. Rina Kartika', 'pediatric', 'Pediatrician', TRUE)
ON CONFLICT (name) DO NOTHING;

-- Keep the next 30 days of weekday slots available. Called by the workflow
-- before showing dates, so the POC does not go stale.
CREATE OR REPLACE FUNCTION ensure_slots() RETURNS void AS $$
BEGIN
  INSERT INTO doctor_slots (doctor_id, doctor_name, specialty, slot_date, slot_time, status)
  SELECT d.id, d.name, d.specialty, gs::date, t.slot_time, 'available'
  FROM doctors d
  CROSS JOIN generate_series(CURRENT_DATE, CURRENT_DATE + 30, interval '1 day') AS gs
  CROSS JOIN (VALUES ('09:00'), ('10:00'), ('11:00'), ('14:00'), ('15:00'), ('16:00')) AS t(slot_time)
  WHERE d.active
    AND EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
  ON CONFLICT (doctor_id, slot_date, slot_time) DO NOTHING;
END;
$$ LANGUAGE plpgsql;

SELECT ensure_slots();
