import json

import pytest

from finance_assistant.accounts import create_account, sign_in


def test_created_account_can_sign_in(tmp_path):
    path = tmp_path / "users.json"
    assert create_account(path, "Khoa", "Khoa@Example.com ", "secret123") == "Khoa"
    assert sign_in(path, "khoa@example.com", "secret123") == "Khoa"


def test_password_is_not_stored_as_text(tmp_path):
    path = tmp_path / "users.json"
    create_account(path, "Khoa", "khoa@example.com", "secret123")
    assert "secret123" not in path.read_text(encoding="utf-8")
    assert set(json.loads(path.read_text(encoding="utf-8"))["khoa@example.com"]) == {
        "name", "salt", "hash"
    }


def test_wrong_password_or_unknown_email_is_rejected(tmp_path):
    path = tmp_path / "users.json"
    create_account(path, "Khoa", "khoa@example.com", "secret123")
    with pytest.raises(ValueError, match="Wrong email or password"):
        sign_in(path, "khoa@example.com", "secret124")
    with pytest.raises(ValueError, match="Wrong email or password"):
        sign_in(path, "nobody@example.com", "secret123")


def test_duplicate_email_is_rejected(tmp_path):
    path = tmp_path / "users.json"
    create_account(path, "Khoa", "khoa@example.com", "secret123")
    with pytest.raises(ValueError, match="already exists"):
        create_account(path, "Other", "KHOA@example.com", "another123")


@pytest.mark.parametrize(
    ("name", "email", "password", "message"),
    [
        ("", "khoa@example.com", "secret123", "name"),
        ("Khoa", "not-an-email", "secret123", "valid email"),
        ("Khoa", "khoa@example.com", "short", "at least 8"),
    ],
)
def test_invalid_sign_up_is_rejected(tmp_path, name, email, password, message):
    path = tmp_path / "users.json"
    with pytest.raises(ValueError, match=message):
        create_account(path, name, email, password)
    assert not path.exists()
