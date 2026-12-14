from app.counselor_portal import _active_lesson


def test_counselor_observes_grade_and_preserves_old_calendar():
    profile = {"grade": "پایه ۱۰", "track": "علوم تجربی"}
    for lesson in ("اجتماعی", "مطالعات اجتماعی", "علوم", "علوم عمومی", "هندسه", "حسابان"):
        assert not _active_lesson(profile, lesson, "2099-12-12")
        assert _active_lesson(profile, lesson, "2024-01-01")
    for lesson in ("شیمی", "زیست شناسی", "عربی", "مرور آزمایشی"):
        assert _active_lesson(profile, lesson, "2099-12-12")
    profile["track"] = "ریاضی"
    assert not _active_lesson(profile, "زیست", "2099-12-12")
    assert _active_lesson(profile, "هندسه", "2099-12-12")
    profile.update(grade="پایه نهم", track="")
    assert _active_lesson(profile, "علوم", "2099-12-12")
    assert not _active_lesson(profile, "هندسه", "2099-12-12")
    assert _active_lesson(profile, "هندسه", "2024-01-01")
