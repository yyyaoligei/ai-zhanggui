import pytest
from sqlalchemy import select

from app import cli
from app.db import Base, SessionLocal, engine
from app.models import Staff


@pytest.fixture()
def empty_db():
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)


def owners():
    with SessionLocal() as db:
        return [(s.name, s.role) for s in db.scalars(select(Staff))]


def test_ensure_owner_creates_first_owner_from_env(empty_db, monkeypatch):
    monkeypatch.setenv("AIZG_OWNER_NAME", "老何")
    monkeypatch.setenv("AIZG_OWNER_PIN", "2468")
    cli.ensure_owner()
    assert owners() == [("老何", "owner")]


def test_ensure_owner_does_nothing_when_staff_exists(empty_db, monkeypatch):
    cli.add_owner("老板", "1234")
    monkeypatch.setenv("AIZG_OWNER_NAME", "老何")
    monkeypatch.setenv("AIZG_OWNER_PIN", "2468")
    cli.ensure_owner()
    assert owners() == [("老板", "owner")]


def test_ensure_owner_skips_without_env(empty_db, monkeypatch):
    monkeypatch.delenv("AIZG_OWNER_NAME", raising=False)
    monkeypatch.delenv("AIZG_OWNER_PIN", raising=False)
    cli.ensure_owner()
    assert owners() == []


def test_ensure_owner_rejects_bad_pin(empty_db, monkeypatch):
    monkeypatch.setenv("AIZG_OWNER_NAME", "老何")
    monkeypatch.setenv("AIZG_OWNER_PIN", "12")
    with pytest.raises(SystemExit):
        cli.ensure_owner()
    assert owners() == []
