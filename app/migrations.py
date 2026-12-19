import sqlite3
from contextlib import closing
from datetime import datetime, timezone

from . import db

TARGET_VERSION = 18


def backup_before_migration():
    if not db.DB.exists() or db.DB.stat().st_size == 0:
        return None
    with closing(sqlite3.connect(db.DB.resolve().as_uri() + "?mode=ro", uri=True)) as source:
        try:
            row = source.execute("SELECT MAX(version) FROM schema_migrations").fetchone()
            if row and (row[0] or 0) >= TARGET_VERSION:
                return None
        except sqlite3.OperationalError as error:
            if "no such table: schema_migrations" not in str(error):
                raise

        stamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S_%f")
        dest = db.DB.with_name(f"{db.DB.name}.pre_migration_{stamp}.bak")
        pending = dest.with_suffix(".tmp")
        try:
            pending.touch(mode=0o600, exist_ok=False)
            with closing(sqlite3.connect(pending)) as backup:
                source.backup(backup)
            pending.replace(dest)
        finally:
            pending.unlink(missing_ok=True)
    print(f"[MIGRATION] database backup: {dest}", flush=True)
    return dest


def _column_exists(c, table, column):
    return any(r[1] == column for r in c.execute(f"PRAGMA table_info({table})").fetchall())

def _add_column(c, table, column, definition):
    if not _column_exists(c, table, column):
        c.execute(f"ALTER TABLE {table} ADD COLUMN {column} {definition}")

def migrate():
    c = db.conn()
    c.execute("CREATE TABLE IF NOT EXISTS schema_migrations(version INTEGER PRIMARY KEY, applied_at TEXT DEFAULT CURRENT_TIMESTAMP)")
    current = c.execute("SELECT COALESCE(MAX(version),0) v FROM schema_migrations").fetchone()["v"]
    if current >= TARGET_VERSION:
        c.close()
        return False

    c.executescript("""
    CREATE TABLE IF NOT EXISTS student_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        goal TEXT NOT NULL,
        target_value TEXT,
        status TEXT DEFAULT 'active',
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id)
    );
    CREATE TABLE IF NOT EXISTS daily_reports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        report_date TEXT NOT NULL,
        study_hours REAL DEFAULT 0,
        plan_execution REAL DEFAULT 0,
        subjects_json TEXT,
        practice_count INTEGER DEFAULT 0,
        main_problem TEXT,
        satisfaction TEXT,
        tomorrow_goal TEXT,
        status TEXT DEFAULT 'pending',
        analysis_status TEXT DEFAULT 'pending',
        analysis_json TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(student_id, report_date),
        FOREIGN KEY(student_id) REFERENCES students(id)
    );
    CREATE TABLE IF NOT EXISTS daily_report_answers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        report_id INTEGER NOT NULL,
        question_key TEXT NOT NULL,
        answer TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(report_id, question_key),
        FOREIGN KEY(report_id) REFERENCES daily_reports(id) ON DELETE CASCADE
    );
    CREATE TABLE IF NOT EXISTS student_progress (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        report_date TEXT NOT NULL,
        study_hours REAL,
        plan_execution REAL,
        practice_count INTEGER,
        status TEXT DEFAULT 'normal',
        trend TEXT,
        evidence_json TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(student_id, report_date),
        FOREIGN KEY(student_id) REFERENCES students(id)
    );
    CREATE TABLE IF NOT EXISTS ai_flags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        report_id INTEGER,
        flag_type TEXT NOT NULL,
        severity TEXT NOT NULL,
        reason TEXT NOT NULL,
        status TEXT DEFAULT 'open',
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        resolved_at TEXT,
        FOREIGN KEY(student_id) REFERENCES students(id),
        FOREIGN KEY(report_id) REFERENCES daily_reports(id)
    );
    CREATE TABLE IF NOT EXISTS ai_recommendations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        report_id INTEGER,
        recommendation TEXT NOT NULL,
        priority INTEGER DEFAULT 1,
        source TEXT DEFAULT 'rule_engine',
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id),
        FOREIGN KEY(report_id) REFERENCES daily_reports(id)
    );
    CREATE TABLE IF NOT EXISTS counselors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        telegram_id INTEGER UNIQUE,
        active INTEGER DEFAULT 1,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    );
    CREATE TABLE IF NOT EXISTS student_counselor_assignments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        counselor_id INTEGER NOT NULL,
        active INTEGER DEFAULT 1,
        assigned_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id),
        FOREIGN KEY(counselor_id) REFERENCES counselors(id)
    );
    CREATE TABLE IF NOT EXISTS counselor_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        counselor_id INTEGER,
        note TEXT NOT NULL,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id),
        FOREIGN KEY(counselor_id) REFERENCES counselors(id)
    );
    CREATE TABLE IF NOT EXISTS followups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        counselor_id INTEGER,
        followup_type TEXT DEFAULT 'general',
        priority TEXT DEFAULT 'normal',
        status TEXT DEFAULT 'open',
        due_at TEXT,
        note TEXT,
        completed_at TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id),
        FOREIGN KEY(counselor_id) REFERENCES counselors(id)
    );
    CREATE TABLE IF NOT EXISTS leads (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        telegram_id INTEGER,
        name TEXT,
        phone TEXT,
        source TEXT,
        status TEXT DEFAULT 'lead',
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT DEFAULT CURRENT_TIMESTAMP
    );
    CREATE TABLE IF NOT EXISTS lead_contacts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lead_id INTEGER NOT NULL,
        result TEXT NOT NULL,
        note TEXT,
        contacted_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(lead_id) REFERENCES leads(id)
    );
    CREATE TABLE IF NOT EXISTS lead_status_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lead_id INTEGER NOT NULL,
        old_status TEXT,
        new_status TEXT NOT NULL,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(lead_id) REFERENCES leads(id)
    );
    CREATE TABLE IF NOT EXISTS evaluations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER,
        lead_id INTEGER,
        evaluation_type TEXT,
        status TEXT DEFAULT 'new',
        result_json TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id),
        FOREIGN KEY(lead_id) REFERENCES leads(id)
    );
    CREATE TABLE IF NOT EXISTS registrations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        service TEXT NOT NULL,
        amount REAL,
        status TEXT DEFAULT 'registered',
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(student_id) REFERENCES students(id)
    );
    CREATE TABLE IF NOT EXISTS notifications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER,
        kind TEXT NOT NULL,
        scheduled_for TEXT,
        sent_at TEXT,
        status TEXT DEFAULT 'pending',
        payload_json TEXT,
        UNIQUE(student_id, kind, scheduled_for),
        FOREIGN KEY(student_id) REFERENCES students(id)
    );
    CREATE TABLE IF NOT EXISTS audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        actor_type TEXT NOT NULL,
        actor_id TEXT,
        action TEXT NOT NULL,
        entity_type TEXT,
        entity_id TEXT,
        old_value TEXT,
        new_value TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    );
    CREATE TABLE IF NOT EXISTS imports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        filename TEXT,
        import_type TEXT,
        status TEXT DEFAULT 'preview',
        total_rows INTEGER DEFAULT 0,
        new_rows INTEGER DEFAULT 0,
        duplicate_rows INTEGER DEFAULT 0,
        invalid_rows INTEGER DEFAULT 0,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    );
    CREATE TABLE IF NOT EXISTS import_rows (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        import_id INTEGER NOT NULL,
        row_number INTEGER,
        status TEXT,
        reason TEXT,
        payload_json TEXT,
        FOREIGN KEY(import_id) REFERENCES imports(id) ON DELETE CASCADE
    );
    CREATE INDEX IF NOT EXISTS idx_daily_reports_student_date ON daily_reports(student_id, report_date);
    CREATE INDEX IF NOT EXISTS idx_progress_student_date ON student_progress(student_id, report_date);
    CREATE INDEX IF NOT EXISTS idx_flags_student_status ON ai_flags(student_id, status);
    CREATE INDEX IF NOT EXISTS idx_followups_status_due ON followups(status, due_at);
    """)
    _add_column(c, "ai_analyses", "structured_json", "TEXT")
    _add_column(c, "ai_analyses", "status", "TEXT DEFAULT 'completed'")

    # v3: time-limited student service access / monetization entitlement.
    if current < 3:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS student_access (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            plan_code TEXT NOT NULL DEFAULT 'trial',
            status TEXT NOT NULL DEFAULT 'pending',
            starts_at TEXT,
            expires_at TEXT,
            approved_by TEXT,
            note TEXT,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(student_id) REFERENCES students(id)
        );
        CREATE INDEX IF NOT EXISTS idx_student_access_student_status
            ON student_access(student_id,status,expires_at);
        CREATE TABLE IF NOT EXISTS access_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            action TEXT NOT NULL,
            plan_code TEXT,
            starts_at TEXT,
            expires_at TEXT,
            actor TEXT,
            note TEXT,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(student_id) REFERENCES students(id)
        );
        CREATE INDEX IF NOT EXISTS idx_access_events_student
            ON access_events(student_id,created_at);
        """)

    # v2: call-center agents, call logs and sales attribution.
    if current < 2:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS call_center_agents (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            phone TEXT,
            active INTEGER DEFAULT 1,
            monthly_base REAL DEFAULT 2500000,
            commission_rate REAL DEFAULT 0.05,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS call_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            lead_id INTEGER NOT NULL,
            agent_id INTEGER NOT NULL,
            result TEXT NOT NULL,
            effective INTEGER DEFAULT 0,
            converted INTEGER DEFAULT 0,
            note TEXT,
            contacted_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(lead_id) REFERENCES leads(id),
            FOREIGN KEY(agent_id) REFERENCES call_center_agents(id)
        );
        CREATE INDEX IF NOT EXISTS idx_call_logs_agent_date ON call_logs(agent_id,contacted_at);
        CREATE INDEX IF NOT EXISTS idx_call_logs_lead ON call_logs(lead_id);
        """)
        cols=[r[1] for r in c.execute("PRAGMA table_info(registrations)").fetchall()]
        if "sales_agent_id" not in cols:
            c.execute("ALTER TABLE registrations ADD COLUMN sales_agent_id INTEGER")

    # v4: persistent psychological-assessment entitlement and resumable sessions.
    # This is additive and non-destructive: no student, assessment, or psych result rows are altered.
    if current < 4:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS psych_entitlements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            access_id INTEGER NOT NULL,
            screening_version TEXT,
            max_attempts INTEGER NOT NULL DEFAULT 1,
            used_attempts INTEGER NOT NULL DEFAULT 0,
            status TEXT NOT NULL DEFAULT 'available',
            consent_at TEXT,
            last_completed_at TEXT,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
            UNIQUE(student_id,access_id),
            FOREIGN KEY(student_id) REFERENCES students(id),
            FOREIGN KEY(access_id) REFERENCES student_access(id)
        );
        CREATE INDEX IF NOT EXISTS idx_psych_entitlements_student
            ON psych_entitlements(student_id,status,updated_at);

        CREATE TABLE IF NOT EXISTS psych_sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            access_id INTEGER NOT NULL,
            screening_version TEXT,
            status TEXT NOT NULL DEFAULT 'active',
            state_json TEXT NOT NULL,
            consent_at TEXT,
            started_at TEXT DEFAULT CURRENT_TIMESTAMP,
            updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
            completed_at TEXT,
            FOREIGN KEY(student_id) REFERENCES students(id),
            FOREIGN KEY(access_id) REFERENCES student_access(id)
        );
        CREATE INDEX IF NOT EXISTS idx_psych_sessions_student_status
            ON psych_sessions(student_id,status,updated_at);
        """)
        c.execute(
            "INSERT INTO schema_migrations(version, applied_at) VALUES(4,CURRENT_TIMESTAMP)"
        )

    # v5: counselor web accounts; additive only, existing students and counseling history remain intact.
    if current < 5:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS counselor_accounts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            counselor_id INTEGER NOT NULL UNIQUE,
            username TEXT NOT NULL UNIQUE,
            password_hash TEXT NOT NULL,
            active INTEGER NOT NULL DEFAULT 1,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(counselor_id) REFERENCES counselors(id)
        );
        CREATE INDEX IF NOT EXISTS idx_counselor_accounts_active
            ON counselor_accounts(active,username);
        """)
        c.execute("INSERT OR REPLACE INTO schema_migrations(version, applied_at) VALUES(5,CURRENT_TIMESTAMP)")

    # v6: short-lived Telegram login challenges and revocable mobile sessions.
    # Additive only; existing student records and academic history are untouched.
    if current < 6:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_auth_challenges (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            challenge_id TEXT NOT NULL UNIQUE,
            secret_hash TEXT NOT NULL,
            telegram_id INTEGER,
            status TEXT NOT NULL DEFAULT 'pending',
            expires_at TEXT NOT NULL,
            created_at TEXT NOT NULL,
            approved_at TEXT,
            consumed_at TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_mobile_challenges_status_expiry
            ON mobile_auth_challenges(status,expires_at);
        CREATE TABLE IF NOT EXISTS mobile_sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            telegram_id INTEGER NOT NULL,
            access_token_hash TEXT NOT NULL UNIQUE,
            refresh_token_hash TEXT NOT NULL UNIQUE,
            access_expires_at TEXT NOT NULL,
            refresh_expires_at TEXT NOT NULL,
            created_at TEXT NOT NULL,
            revoked_at TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_mobile_sessions_telegram
            ON mobile_sessions(telegram_id,revoked_at);
        """)
        c.execute("INSERT OR REPLACE INTO schema_migrations(version, applied_at) VALUES(6,CURRENT_TIMESTAMP)")

    # v7: idempotent offline study activity ingestion, isolated from legacy daily reports.
    if current < 7:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_study_activities (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            event_id TEXT NOT NULL,
            subject TEXT NOT NULL,
            activity_type TEXT NOT NULL,
            duration_minutes INTEGER NOT NULL,
            test_count INTEGER NOT NULL DEFAULT 0,
            client_created_at TEXT NOT NULL,
            received_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            UNIQUE(student_id,event_id),
            FOREIGN KEY(student_id) REFERENCES students(id)
        );
        CREATE INDEX IF NOT EXISTS idx_mobile_study_student_date
            ON mobile_study_activities(student_id,client_created_at);
        """)
        c.execute("INSERT OR REPLACE INTO schema_migrations(version, applied_at) VALUES(7,CURRENT_TIMESTAMP)")

    if current < 8:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_plan_receipts (
            plan_id INTEGER PRIMARY KEY REFERENCES plans(id),
            received_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS mobile_report_feedback (
            activity_id INTEGER NOT NULL REFERENCES mobile_study_activities(id),
            assignment_id INTEGER NOT NULL REFERENCES student_counselor_assignments(id),
            message TEXT NOT NULL,
            updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY(activity_id, assignment_id)
        );
        """)

    if current < 9:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_coaching_requests (
            activity_id INTEGER NOT NULL REFERENCES mobile_study_activities(id),
            assignment_id INTEGER NOT NULL REFERENCES student_counselor_assignments(id),
            topic TEXT NOT NULL CHECK(topic IN ('review', 'plan')),
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY(activity_id, assignment_id)
        );
        """)

    if current < 10:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_equation_help (
            assignment_id INTEGER NOT NULL REFERENCES student_counselor_assignments(id),
            event_id TEXT NOT NULL,
            question_id TEXT NOT NULL,
            answer INTEGER,
            hint_count INTEGER NOT NULL,
            mistake_count INTEGER NOT NULL,
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY(assignment_id, event_id)
        );
        """)

    if current < 11:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_advisor_messages (
            id INTEGER PRIMARY KEY,
            assignment_id INTEGER NOT NULL REFERENCES student_counselor_assignments(id),
            event_id TEXT NOT NULL,
            author TEXT NOT NULL CHECK (author IN ('student', 'counselor')),
            text TEXT NOT NULL,
            audio BLOB,
            reply_to INTEGER REFERENCES mobile_advisor_messages(id),
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            UNIQUE (assignment_id, author, event_id)
        );
        CREATE INDEX IF NOT EXISTS idx_mobile_advisor_thread
            ON mobile_advisor_messages(assignment_id, id DESC);
        """)

    if current < 12:
        c.executescript("""
        CREATE TABLE IF NOT EXISTS mobile_advisor_attachments (
            message_id INTEGER PRIMARY KEY REFERENCES mobile_advisor_messages(id),
            payload BLOB NOT NULL,
            media_type TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS mobile_plan_task_completion (
            plan_id INTEGER NOT NULL REFERENCES plans(id),
            task_index INTEGER NOT NULL,
            completed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (plan_id, task_index)
        );
        """)

    if current < 13:
        session_fields = {row[1] for row in c.execute("PRAGMA table_info(mobile_sessions)")}
        if "independent" not in session_fields:
            c.execute("ALTER TABLE mobile_sessions ADD COLUMN independent INTEGER NOT NULL DEFAULT 0")
        c.executescript("""
        CREATE TABLE IF NOT EXISTS student_credentials (
            student_id INTEGER PRIMARY KEY REFERENCES students(id),
            code TEXT NOT NULL UNIQUE,
            enrollment_key TEXT UNIQUE,
            salt TEXT NOT NULL,
            digest TEXT NOT NULL,
            temporary_until TEXT,
            failures INTEGER NOT NULL DEFAULT 0,
            locked_until TEXT
        );
        CREATE TABLE IF NOT EXISTS student_credential_events (
            id INTEGER PRIMARY KEY,
            student_id INTEGER NOT NULL REFERENCES students(id),
            event TEXT NOT NULL,
            actor TEXT NOT NULL,
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        );
        """)

    if current < 14:
        fields = {row[1] for row in c.execute("PRAGMA table_info(mobile_advisor_messages)")}
        if "read_at" not in fields:
            c.execute("ALTER TABLE mobile_advisor_messages ADD COLUMN read_at TEXT")

    if current < 15:
        c.execute("""CREATE TABLE IF NOT EXISTS counselor_meetings (
            assignment_id INTEGER NOT NULL REFERENCES student_counselor_assignments(id),
            starts_at TEXT NOT NULL,
            PRIMARY KEY (assignment_id, starts_at)
        )""")

    if current < 16:
        fields = {r[1] for r in c.execute("PRAGMA table_info(mobile_study_activities)")}
        if "live_json" not in fields:
            c.execute("ALTER TABLE mobile_study_activities ADD COLUMN live_json TEXT NOT NULL DEFAULT ''")

    if current < 17:
        c.execute("""CREATE TABLE IF NOT EXISTS mobile_personal_plan (
            assignment_id INTEGER PRIMARY KEY REFERENCES student_counselor_assignments(id),
            revision INTEGER NOT NULL,
            cells TEXT NOT NULL
        )""")

    if current < 18:
        c.execute("""CREATE TABLE IF NOT EXISTS family_report_access (
            student_id INTEGER PRIMARY KEY REFERENCES students(id),
            assignment_id INTEGER NOT NULL REFERENCES student_counselor_assignments(id),
            invite_hash TEXT UNIQUE,
            session_hash TEXT UNIQUE,
            expires_at INTEGER NOT NULL,
            CHECK ((invite_hash IS NULL) != (session_hash IS NULL))
        )""")

    c.execute("INSERT OR REPLACE INTO schema_migrations(version, applied_at) VALUES(?,CURRENT_TIMESTAMP)", (TARGET_VERSION,))
    c.commit()
    c.close()
    print(f"[MIGRATION] schema version {TARGET_VERSION} applied", flush=True)
    return True
