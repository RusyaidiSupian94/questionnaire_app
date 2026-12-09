-- Questionnaire webapp schema (SQLite)
-- Run with foreign keys on: PRAGMA foreign_keys = ON;
-- Notes for migrating to PostgreSQL/MySQL:
--   * INTEGER PRIMARY KEY AUTOINCREMENT -> GENERATED ... AS IDENTITY (PG) / AUTO_INCREMENT (MySQL)
--   * is_* columns are INTEGER 0/1 -> BOOLEAN
--   * Timestamps are stored as UTC text 'YYYY-MM-DD HH:MM:SS' -> TIMESTAMP
--   * Partial unique indexes (WHERE ...) work in PG, not in MySQL (use a generated column there)

PRAGMA foreign_keys = ON;

-- ============================================================
-- USER / EMPLOYEE / ROLE
-- ============================================================
CREATE TABLE user (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    email          TEXT    NOT NULL UNIQUE,
    password_hash  TEXT    NOT NULL,
    is_active      INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at     TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- One-time tokens for "set / reset password" emails (only the SHA-256 hash is stored)
CREATE TABLE password_token (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id     INTEGER NOT NULL REFERENCES user(id),
    token_hash  TEXT    NOT NULL UNIQUE,
    expires_at  TEXT    NOT NULL,
    used_at     TEXT,
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE department (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    name       TEXT    NOT NULL UNIQUE,
    is_active  INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE position (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    name       TEXT    NOT NULL UNIQUE,
    is_active  INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE employee (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id        INTEGER NOT NULL UNIQUE REFERENCES user(id),
    employee_no    TEXT    NOT NULL UNIQUE,
    name           TEXT    NOT NULL,
    email          TEXT    NOT NULL UNIQUE,   -- must match user.email (checked in app)
    department_id  INTEGER NOT NULL REFERENCES department(id),
    position_id    INTEGER NOT NULL REFERENCES position(id),
    is_active      INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at     TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX ix_employee_department ON employee(department_id);
CREATE INDEX ix_employee_position   ON employee(position_id);

CREATE TABLE role (
    id    INTEGER PRIMARY KEY AUTOINCREMENT,
    code  TEXT NOT NULL UNIQUE,   -- SUPER_ADMIN, ADMIN
    name  TEXT NOT NULL
);

CREATE TABLE mapping_role (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    employee_id INTEGER NOT NULL REFERENCES employee(id),
    role_id     INTEGER NOT NULL REFERENCES role(id),
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (employee_id, role_id) REFERENCES mapping_answer(employee_id, role_id)
);
CREATE INDEX ix_mapping_role_role ON mapping_role(role_id);

-- ============================================================
-- BATCH / QUESTION / ANSWER
-- ============================================================
CREATE TABLE batch (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    title        TEXT    NOT NULL,
    description  TEXT,
    start_at     TEXT,
    end_at       TEXT,
    status       TEXT    NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','closed')),
    is_scored    INTEGER NOT NULL DEFAULT 0 CHECK (is_scored IN (0,1)),
    created_by   INTEGER NOT NULL REFERENCES user(id),
    created_at   TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (end_at IS NULL OR start_at IS NULL OR end_at >= start_at)
);

CREATE TABLE question (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id     INTEGER NOT NULL REFERENCES batch(id),
    text         TEXT    NOT NULL,
    type         TEXT    NOT NULL CHECK (type IN ('single','multiple','text')),
    sort_order   INTEGER NOT NULL DEFAULT 0,
    is_required  INTEGER NOT NULL DEFAULT 1 CHECK (is_required IN (0,1)),
    max_score    REAL,
    is_active    INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at   TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX ix_question_batch ON question(batch_id, sort_order);

CREATE TABLE answer (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    text        TEXT    NOT NULL,
    is_active   INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Which answers are offered for which question (admin decides per question).
CREATE TABLE mapping_answer (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    question_id INTEGER NOT NULL REFERENCES question(id),
    answer_id   INTEGER NOT NULL REFERENCES answer(id),
    sort_order  INTEGER NOT NULL DEFAULT 0,
    is_correct  INTEGER NOT NULL DEFAULT 0 CHECK (is_correct IN (0,1)),
    score       REAL,
    FOREIGN KEY (question_id, answer_id) REFERENCES mapping_answer(question_id, answer_id)
);
CREATE INDEX ix_mapping_answer_answer ON mapping_answer(answer_id);

-- ============================================================
-- INVITATION / SUBMISSION / RESULT
-- ============================================================
CREATE TABLE batch_invitation (
    id               INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id         INTEGER NOT NULL REFERENCES batch(id),
    user_id          INTEGER NOT NULL REFERENCES user(id),
    token            TEXT    NOT NULL UNIQUE,   -- store a hash of the token in production
    sent_at          TEXT,
    last_reminded_at TEXT,
    created_at       TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (batch_id, user_id)
);

CREATE TABLE submission (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id      INTEGER NOT NULL REFERENCES batch(id),
    user_id       INTEGER NOT NULL REFERENCES user(id),
    status        TEXT    NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','submitted')),
    started_at    TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    submitted_at  TEXT,
    updated_at    TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    total_score   REAL,
    UNIQUE (batch_id, user_id)            -- one submission per user per batch (editable)
);
CREATE INDEX ix_submission_user ON submission(user_id);

CREATE TABLE result (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    submission_id INTEGER NOT NULL REFERENCES submission(id) ON DELETE CASCADE,
    question_id   INTEGER NOT NULL REFERENCES question(id),
    answer_id     INTEGER,                -- NULL for free-text
    answer_text   TEXT,                   -- used for free-text
    score         REAL,
    created_at    TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (answer_id IS NOT NULL OR answer_text IS NOT NULL),
    -- selected answer must be one offered for that question
    FOREIGN KEY (question_id, answer_id) REFERENCES mapping_answer(question_id, answer_id)
);
-- multiple choice: one row per selected option
CREATE UNIQUE INDEX ux_result_choice ON result(submission_id, question_id, answer_id)
    WHERE answer_id IS NOT NULL;
-- free text: one row per question
CREATE UNIQUE INDEX ux_result_text ON result(submission_id, question_id)
    WHERE answer_id IS NULL;
CREATE INDEX ix_result_question ON result(question_id);

-- ============================================================
-- EMAIL SETUP
-- ============================================================
CREATE TABLE email_config (
    id                 INTEGER PRIMARY KEY CHECK (id = 1),   -- single row
    smtp_host          TEXT    NOT NULL,
    smtp_port          INTEGER NOT NULL,
    username           TEXT,
    password_encrypted TEXT,
    from_email         TEXT    NOT NULL,
    from_name          TEXT,
    use_tls            INTEGER NOT NULL DEFAULT 1 CHECK (use_tls IN (0,1)),
    updated_at         TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE email_content (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id    INTEGER REFERENCES batch(id),     -- NULL = default template
    type        TEXT    NOT NULL CHECK (type IN ('invite','reminder','thanks','set_password')),
    subject     TEXT    NOT NULL,
    body        TEXT    NOT NULL,
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE UNIQUE INDEX ux_email_content_batch   ON email_content(batch_id, type) WHERE batch_id IS NOT NULL;
CREATE UNIQUE INDEX ux_email_content_default ON email_content(type)           WHERE batch_id IS NULL;

CREATE TABLE email_log (
    id               INTEGER PRIMARY KEY AUTOINCREMENT,
    email_content_id INTEGER NOT NULL REFERENCES email_content(id),
    batch_id         INTEGER REFERENCES batch(id),
    user_id          INTEGER NOT NULL REFERENCES user(id),
    status           TEXT    NOT NULL CHECK (status IN ('sent','failed')),
    error            TEXT,
    sent_at          TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    sent_by          INTEGER REFERENCES user(id)
);
CREATE INDEX ix_email_log_user  ON email_log(user_id);
CREATE INDEX ix_email_log_batch ON email_log(batch_id);

-- ============================================================
-- SEED
-- ============================================================
INSERT INTO role (code, name) VALUES ('SUPER_ADMIN', 'Super Admin'), ('ADMIN', 'Admin');
