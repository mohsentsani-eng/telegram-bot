"""Bounded private messages for an active student–counselor assignment."""
import re
import struct
from contextlib import closing

from . import db

MAX_AUDIO_BYTES = 640_044
MAX_MESSAGES = 200
MAX_VOICE_MESSAGES = 25
EVENT_ID = re.compile(r"[a-f0-9]{32}")


def valid_audio(audio: bytes) -> bool:
    if not 44 < len(audio) <= MAX_AUDIO_BYTES or len(audio) % 2:
        return False
    return audio[:44] == struct.pack(
        "<4sI4s4sIHHIIHH4sI",
        b"RIFF", len(audio) - 8, b"WAVE", b"fmt ", 16, 1, 1,
        16000, 32000, 2, 16, b"data", len(audio) - 44,
    )


def assignment(c, student_id, *, counselor_id=None):
    return c.execute(
        """SELECT a.id FROM student_counselor_assignments a
           JOIN counselors co ON co.id=a.counselor_id AND co.active=1
           WHERE a.student_id=? AND a.active=1 AND (? IS NULL OR a.counselor_id=?)
           ORDER BY a.id DESC LIMIT 1""", (student_id, counselor_id, counselor_id),
    ).fetchone()


def messages(c, assignment_id):
    return [dict(row) for row in c.execute(
        """SELECT id, event_id, author, text, audio IS NOT NULL AS has_audio,
                  reply_to, created_at
           FROM mobile_advisor_messages WHERE assignment_id=? ORDER BY id DESC LIMIT 60""",
        (assignment_id,),
    )]


def save(student_id, assignment_id, event_id, author, text, audio=None,
         *, counselor_id=None, reply_to=None):
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        active = assignment(c, student_id, counselor_id=counselor_id)
        if active is None or active["id"] != assignment_id:
            return "unavailable"
        existing = c.execute(
            """SELECT text,audio,reply_to FROM mobile_advisor_messages
               WHERE assignment_id=? AND author=? AND event_id=?""",
            (assignment_id, author, event_id),
        ).fetchone()
        if existing:
            return "saved" if tuple(existing) == (text, audio, reply_to) else "conflict"
        if reply_to is not None and not c.execute(
            "SELECT 1 FROM mobile_advisor_messages WHERE id=? AND assignment_id=? AND author='student'",
            (reply_to, assignment_id),
        ).fetchone():
            return "unavailable"
        count = c.execute(
            "SELECT COUNT(*) FROM mobile_advisor_messages WHERE assignment_id=? AND author=?",
            (assignment_id, author),
        ).fetchone()[0]
        if count >= MAX_MESSAGES:
            return "full"
        if audio is not None and c.execute(
            "SELECT COUNT(*) FROM mobile_advisor_messages WHERE assignment_id=? AND audio IS NOT NULL",
            (assignment_id,),
        ).fetchone()[0] >= MAX_VOICE_MESSAGES:
            return "full"
        c.execute(
            """INSERT INTO mobile_advisor_messages(assignment_id,event_id,author,text,audio,reply_to)
               VALUES(?,?,?,?,?,?)""", (assignment_id, event_id, author, text, audio, reply_to),
        )
        return "saved"
