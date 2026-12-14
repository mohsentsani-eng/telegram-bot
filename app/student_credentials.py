"""Center-issued credentials for the existing student identity."""
import hashlib
import secrets
from contextlib import closing
from datetime import datetime, timedelta, timezone

from . import db

ROUNDS = 600_000
TEMPORARY_HOURS = 24


class DuplicateEnrollment(Exception):
    pass


def _digest(password, salt):
    return hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), ROUNDS).hex()


def password_record(password):
    salt = secrets.token_hex(16)
    return salt, _digest(password, salt)


def issue(student_id, *, new_student=None, enrollment_key=None):
    """Create or reset a credential. Return the temporary password only once."""
    temporary = secrets.token_urlsafe(18)
    salt, digest = password_record(temporary)
    now = datetime.now(timezone.utc)
    expiry = (now + timedelta(hours=TEMPORARY_HOURS)).isoformat()
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        if new_student is not None:
            if c.execute("SELECT 1 FROM student_credentials WHERE enrollment_key=?", (enrollment_key,)).fetchone():
                raise DuplicateEnrollment()
            # Positive identifiers belong to Telegram. Existing foreign keys and
            # bot flows keep their current schema while this account works independently.
            internal_id = -(secrets.randbelow(2**62 - 1) + 1)
            if len(new_student) == 3:
                new_student = (*new_student, "")
            student_id = c.execute(
                """INSERT INTO students(telegram_id,first_name,last_name,grade,track,referral_source)
                   VALUES (?,?,?,?,?, 'apex360')""", (internal_id, *new_student),
            ).lastrowid
        student = c.execute(
            "SELECT telegram_id FROM students WHERE id=? AND registered=1", (student_id,),
        ).fetchone()
        if student is None:
            return None
        existing = c.execute("SELECT code FROM student_credentials WHERE student_id=?", (student_id,)).fetchone()
        code = existing["code"] if existing else "APX-" + secrets.token_hex(8).upper()
        c.execute(
            """INSERT INTO student_credentials(student_id,code,salt,digest,temporary_until,enrollment_key)
               VALUES (?,?,?,?,?,?) ON CONFLICT(student_id) DO UPDATE SET
               salt=excluded.salt,digest=excluded.digest,temporary_until=excluded.temporary_until,
               failures=0,locked_until=NULL""", (student_id, code, salt, digest, expiry, enrollment_key),
        )
        c.execute(
            """UPDATE mobile_sessions SET revoked_at=?
               WHERE telegram_id=? AND independent=1 AND revoked_at IS NULL""",
            (now.isoformat(), student["telegram_id"]),
        )
        audit(c, student_id, "reset" if existing else "issue", "center_admin")
    return student_id, code, temporary


def audit(c, student_id, event, actor):
    c.execute(
        "INSERT INTO student_credential_events(student_id,event,actor) VALUES (?,?,?)",
        (student_id, event, actor),
    )


def verify(c, code, password, now):
    row = c.execute(
        """SELECT sc.*,s.telegram_id FROM student_credentials sc
           JOIN students s ON s.id=sc.student_id WHERE code=? AND s.registered=1""", (code,),
    ).fetchone()
    if row and row["locked_until"] and row["locked_until"] > now.isoformat():
        return None
    salt = row["salt"] if row else "00" * 16
    digest = _digest(password, salt)
    if row is None:
        return None
    if not secrets.compare_digest(digest, row["digest"]):
        locked_until = (now + timedelta(minutes=15)).isoformat()
        c.execute(
            """UPDATE student_credentials SET
               locked_until=CASE WHEN failures>=4 THEN ? ELSE NULL END,
               failures=CASE WHEN failures>=4 THEN 0 ELSE failures+1 END
               WHERE student_id=? AND digest=? AND (locked_until IS NULL OR locked_until<=?)""",
            (locked_until, row["student_id"], row["digest"], now.isoformat()),
        )
        c.commit()
        return None
    return row
