# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: RMIT Store repository documentation, Django and Prometheus documentation; AI-assisted drafting with OpenAI Codex.

"""Deterministic test settings for a CI-provided PostgreSQL service."""

from django.core.exceptions import ImproperlyConfigured

from .base import *  # noqa: F401,F403
from .base import env

database_url = env(
    "TEST_DATABASE_URL",
    default=env(
        "DATABASE_URL",
        default="postgres://rmit:rmit@localhost:5432/rmit_store",
    ),
)
DATABASES = {"default": env.db_url_config(database_url)}
DATABASES["default"]["CONN_MAX_AGE"] = 0

if DATABASES["default"]["ENGINE"] != "django.db.backends.postgresql":
    raise ImproperlyConfigured("Test settings require a PostgreSQL database URL.")

test_database_name = env("TEST_DATABASE_NAME", default="")
if test_database_name:
    DATABASES["default"]["TEST"] = {"NAME": test_database_name}

ALLOWED_HOSTS = ["testserver"]
EMAIL_BACKEND = "django.core.mail.backends.locmem.EmailBackend"
PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.InMemoryStorage"},
    "staticfiles": {"BACKEND": "django.contrib.staticfiles.storage.StaticFilesStorage"},
}
