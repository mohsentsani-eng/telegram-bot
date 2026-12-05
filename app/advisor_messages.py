"""Bounded private messages for an active student–counselor assignment."""
import re
import struct
from contextlib import closing

from . import db

MAX_AUDIO_BYTES = 640_044
MAX_MESSAGES = 200
MAX_VOICE_MESSAGES = 25
EVENT_ID = re.compile(r"[a-f0-9]{32}")


def audio_mime(audio: bytes) -> str:
    return "audio/aac" if audio.startswith(b"\xff") else "audio/wav"


def valid_aac(audio: bytes) -> bool:
    # Validate complete mono AAC-LC ADTS frames at the configured 16 kHz.
    # Allow two encoder padding frames after three minutes.
    offset = frames = 0
    while offset + 7 <= len(audio) and frames < 2815:
        a, b, profile, channels, middle, low, flags = audio[offset:offset + 7]
        size = ((channels & 3) << 11) | (middle << 3) | (low >> 5)
        if (a != 255 or b & 0xF7 != 0xF1 or profile >> 6 != 1
                or (profile >> 2) & 15 != 8
                or ((profile & 1) << 2) | (channels >> 6) != 1
                or flags & 3 or size <= 7 or offset + size > len(audio)):
            return False
        offset += size
        frames += 1
    return frames > 0 and offset == len(audio)


def valid_audio(audio: bytes) -> bool:
    if not audio or len(audio) > MAX_AUDIO_BYTES:
        return False
    if audio.startswith(b"\xff"):
        return valid_aac(audio)
    if len(audio) <= 44 or len(audio) % 2:
        return False
    return audio[:44] == struct.pack(
        "<4sI4s4sIHHIIHH4sI",
        b"RIFF", len(audio) - 8, b"WAVE", b"fmt ", 16, 1, 1,
        16000, 32000, 2, 16, b"data", len(audio) - 44,
    )


def attachment_type(data: bytes):
    if not data or len(data) > MAX_AUDIO_BYTES:
        return None
    if data.startswith(b"\x89PNG\r\n\x1a\n") and data.endswith(b"IEND\xaeB`\x82"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff") and data.endswith(b"\xff\xd9"):
        return "image/jpeg"
    if re.match(rb"%PDF-[12]\.[0-9][\r\n]", data) and data.rstrip().endswith(b"%%EOF"):
        return "application/pdf"
    return None


def read_attachment(student_id, message_id, *, counselor_id=None):
    with closing(db.conn()) as c:
        c.execute("BEGIN")
        active = assignment(c, student_id, counselor_id=counselor_id)
        if active:
            return c.execute(
                """SELECT att.payload,att.media_type FROM mobile_advisor_attachments att
                   JOIN mobile_advisor_messages m ON m.id=att.message_id
                   WHERE m.id=? AND m.assignment_id=?""", (message_id, active["id"]),
            ).fetchone()
    return None


def attachment_filename(media_type):
    extension = {"image/png": "png", "image/jpeg": "jpg", "application/pdf": "pdf"}
    return "apex360." + extension[media_type]


def assignment(c, student_id, *, counselor_id=None):
    return c.execute(
        """SELECT a.id FROM student_counselor_assignments a
           JOIN counselors co ON co.id=a.counselor_id AND co.active=1
           WHERE a.student_id=? AND a.active=1 AND (? IS NULL OR a.counselor_id=?)
           ORDER BY a.id DESC LIMIT 1""", (student_id, counselor_id, counselor_id),
    ).fetchone()


def read_audio(student_id, message_id, *, counselor_id=None):
    with closing(db.conn()) as c:
        c.execute("BEGIN")
        active = assignment(c, student_id, counselor_id=counselor_id)
        if active:
            row = c.execute(
                "SELECT audio FROM mobile_advisor_messages WHERE id=? AND assignment_id=?",
                (message_id, active["id"]),
            ).fetchone()
            if row:
                return row["audio"]
    return None


def message_page(c, assignment_id, before=None):
    rows = [dict(row) for row in c.execute(
        """SELECT m.id, m.event_id, m.author, m.text, m.audio IS NOT NULL AS has_audio,
                  m.reply_to, m.created_at, m.read_at, att.media_type AS attachment_type
           FROM mobile_advisor_messages m
           LEFT JOIN mobile_advisor_attachments att ON att.message_id=m.id
           WHERE m.assignment_id=? AND m.id < COALESCE(?, 9223372036854775807)
           ORDER BY m.id DESC LIMIT 61""",
        (assignment_id, before),
    )]
    return rows[:60], rows[59]["id"] if len(rows) > 60 else None


def mark_read(student_id, message_id, *, counselor_id=None):
    if not 0 < message_id < 2**63:
        return False
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        active = assignment(c, student_id, counselor_id=counselor_id)
        if not active:
            return False
        sender = "student" if counselor_id is not None else "counselor"
        return c.execute(
            """UPDATE mobile_advisor_messages SET read_at=COALESCE(read_at,CURRENT_TIMESTAMP)
               WHERE id=? AND assignment_id=? AND author=?""", (message_id, active["id"], sender),
        ).rowcount == 1


def save(student_id, assignment_id, event_id, author, text, audio=None,
         *, counselor_id=None, reply_to=None, attachment=None):
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        active = assignment(c, student_id, counselor_id=counselor_id)
        if active is None or active["id"] != assignment_id:
            return "unavailable", None
        existing = c.execute(
            """SELECT m.id,m.text,m.audio,m.reply_to,att.payload FROM mobile_advisor_messages m
               LEFT JOIN mobile_advisor_attachments att ON att.message_id=m.id
               WHERE m.assignment_id=? AND m.author=? AND m.event_id=?""",
            (assignment_id, author, event_id),
        ).fetchone()
        if existing:
            if tuple(existing)[1:] == (text, audio, reply_to, attachment):
                return "saved", existing["id"]
            return "conflict", None
        if reply_to is not None and not c.execute(
            "SELECT 1 FROM mobile_advisor_messages WHERE id=? AND assignment_id=? AND author='student'",
            (reply_to, assignment_id),
        ).fetchone():
            return "unavailable", None
        count = c.execute(
            "SELECT COUNT(*) FROM mobile_advisor_messages WHERE assignment_id=? AND author=?",
            (assignment_id, author),
        ).fetchone()[0]
        if count >= MAX_MESSAGES:
            return "full", None
        if (audio is not None or attachment is not None) and c.execute(
            """SELECT COUNT(*) FROM mobile_advisor_messages m
               LEFT JOIN mobile_advisor_attachments att ON att.message_id=m.id
               WHERE m.assignment_id=? AND (m.audio IS NOT NULL OR att.message_id IS NOT NULL)""",
            (assignment_id,),
        ).fetchone()[0] >= MAX_VOICE_MESSAGES:
            return "full", None
        inserted = c.execute(
            """INSERT INTO mobile_advisor_messages(assignment_id,event_id,author,text,audio,reply_to)
               VALUES(?,?,?,?,?,?)""", (assignment_id, event_id, author, text, audio, reply_to),
        )
        if attachment is not None:
            c.execute(
                "INSERT INTO mobile_advisor_attachments VALUES(?,?,?)",
                (inserted.lastrowid, attachment, attachment_type(attachment)),
            )
        return "saved", inserted.lastrowid
