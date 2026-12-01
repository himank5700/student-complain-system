-- ==========================================================
-- Student Complaint Management System - PostgreSQL Schema
-- Compatible with Neon Postgres on Vercel
-- ==========================================================

CREATE TABLE IF NOT EXISTS users (
  id SERIAL PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  email VARCHAR(150) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  role VARCHAR(20) NOT NULL DEFAULT 'student' CHECK (role IN ('student', 'admin')),
  department VARCHAR(100) DEFAULT 'Computer Science',
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_user_email ON users (email);
CREATE INDEX IF NOT EXISTS idx_user_role ON users (role);

CREATE TABLE IF NOT EXISTS complaints (
  id SERIAL PRIMARY KEY,
  complaint_id VARCHAR(30) NOT NULL UNIQUE,
  student_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  category VARCHAR(50) NOT NULL CHECK (category IN (
    'Hostel',
    'Library',
    'Wi-Fi and Internet',
    'Classroom',
    'Laboratory',
    'Transport',
    'Canteen',
    'Other'
  )),
  title VARCHAR(200) NOT NULL,
  description TEXT NOT NULL,
  status VARCHAR(30) NOT NULL DEFAULT 'Submitted' CHECK (status IN (
    'Submitted',
    'Under Review',
    'In Progress',
    'Resolved',
    'Rejected'
  )),
  assigned_department VARCHAR(100) NOT NULL DEFAULT 'Administration',
  admin_comments TEXT DEFAULT NULL,
  resolved_at TIMESTAMPTZ NULL DEFAULT NULL,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_complaint_id ON complaints (complaint_id);
CREATE INDEX IF NOT EXISTS idx_complaint_student ON complaints (student_id);
CREATE INDEX IF NOT EXISTS idx_complaint_status ON complaints (status);
CREATE INDEX IF NOT EXISTS idx_complaint_category ON complaints (category);

CREATE TABLE IF NOT EXISTS complaint_logs (
  id SERIAL PRIMARY KEY,
  complaint_id VARCHAR(30) NOT NULL,
  changed_by_user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  previous_status VARCHAR(50) DEFAULT NULL,
  new_status VARCHAR(50) NOT NULL,
  comment TEXT DEFAULT NULL,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_log_complaint_id ON complaint_logs (complaint_id);

-- Auto-update updated_at timestamp on row updates
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_users_updated_at ON users;
CREATE TRIGGER trg_users_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

DROP TRIGGER IF EXISTS trg_complaints_updated_at ON complaints;
CREATE TRIGGER trg_complaints_updated_at
  BEFORE UPDATE ON complaints
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ==========================================================
-- Sample Seed Data
-- Admin:   Admin@123
-- Student: Student@123
-- ==========================================================
INSERT INTO users (id, name, email, password_hash, role, department) VALUES
(1, 'System Administrator', 'admin@college.edu', '$2a$10$WEiGVAqzi3Il1sy.OONsTOjoYZH74/XxjjzA68KpoR7NtZRqJZeP2', 'admin', 'Administration'),
(2, 'Rahul Sharma', 'student@college.edu', '$2a$10$dGI7it.ds7zKnm5PwbAUuedPF9r5RsLMPdANgS.Yeb7w7eh4cydCW', 'student', 'Computer Science & Engineering'),
(3, 'Priya Patel', 'priya@college.edu', '$2a$10$dGI7it.ds7zKnm5PwbAUuedPF9r5RsLMPdANgS.Yeb7w7eh4cydCW', 'student', 'Electronics & Communication')
ON CONFLICT (id) DO NOTHING;

INSERT INTO complaints (id, complaint_id, student_id, category, title, description, status, assigned_department, admin_comments, resolved_at, created_at) VALUES
(1, 'CMP-1001', 2, 'Hostel', 'Solar water heater not working in Block B', 'The solar water heater on the 3rd floor of Boys Hostel Block B has not been functional for 3 days. Students have to manage with cold water in winter.', 'In Progress', 'Hostel Maintenance', 'Plumbing technician dispatched. Parts ordered.', NULL, NOW() - INTERVAL '4 days'),
(2, 'CMP-1002', 2, 'Wi-Fi and Internet', 'Wi-Fi repeatedly disconnecting in CSE Lab 3', 'During afternoon lab sessions, the access point in CSE Lab 3 drops connections for all 30 students intermittently every 10 minutes.', 'Resolved', 'IT Infrastructure', 'Replaced faulty router and upgraded firmware. Network verified stable.', NOW() - INTERVAL '1 day', NOW() - INTERVAL '5 days'),
(3, 'CMP-1003', 3, 'Library', 'Central AC cooling insufficient in 2nd Floor Reading Hall', 'The second-floor reading hall gets excessively hot and humid during afternoon study hours, making it hard to concentrate.', 'Submitted', 'Estate & Maintenance', NULL, NULL, NOW() - INTERVAL '1 day'),
(4, 'CMP-1004', 2, 'Classroom', 'Ceiling projector flickering in Room 304', 'The HDMI input cable and display bulb in Room 304 keep flickering during lectures, cutting off presentations frequently.', 'Under Review', 'Audio-Visual Support', 'Inspected by AV team, replacement cable scheduled for Friday.', NULL, NOW() - INTERVAL '2 days')
ON CONFLICT (id) DO NOTHING;

INSERT INTO complaint_logs (complaint_id, changed_by_user_id, previous_status, new_status, comment)
SELECT v.complaint_id, v.changed_by_user_id, v.previous_status, v.new_status, v.comment
FROM (VALUES
  ('CMP-1001', 1, 'Submitted', 'Under Review', 'Assigned to hostel warden and maintenance team.'),
  ('CMP-1001', 1, 'Under Review', 'In Progress', 'Plumbing technician dispatched. Parts ordered.'),
  ('CMP-1002', 1, 'Submitted', 'In Progress', 'IT team investigating access point logs.'),
  ('CMP-1002', 1, 'In Progress', 'Resolved', 'Replaced faulty router and upgraded firmware. Network verified stable.'),
  ('CMP-1004', 1, 'Submitted', 'Under Review', 'Inspected by AV team, replacement cable scheduled for Friday.')
) AS v(complaint_id, changed_by_user_id, previous_status, new_status, comment)
WHERE NOT EXISTS (SELECT 1 FROM complaint_logs LIMIT 1);

SELECT setval(pg_get_serial_sequence('users', 'id'), COALESCE((SELECT MAX(id) FROM users), 1));
SELECT setval(pg_get_serial_sequence('complaints', 'id'), COALESCE((SELECT MAX(id) FROM complaints), 1));
SELECT setval(pg_get_serial_sequence('complaint_logs', 'id'), COALESCE((SELECT MAX(id) FROM complaint_logs), 1));
