CREATE TABLE appointments (
  id SERIAL PRIMARY KEY,
  phone TEXT NOT NULL,
  patient_name TEXT,
  treatment TEXT,
  appointment_date DATE,
  appointment_time TEXT,
  status TEXT DEFAULT 'pending',
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE conversation_state (
  phone TEXT PRIMARY KEY,
  step TEXT,
  treatment TEXT,
  appointment_date DATE,
  appointment_time TEXT,
  updated_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE escalations (
  id SERIAL PRIMARY KEY,
  phone TEXT NOT NULL,
  message TEXT NOT NULL,
  reason TEXT,
  status TEXT DEFAULT 'open',
  created_at TIMESTAMP DEFAULT NOW()
);
