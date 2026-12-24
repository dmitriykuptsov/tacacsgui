"""Gunicorn runs as www-data. MySQL verifies that OS identity over its private socket."""
from pathlib import Path

DEBUG = False
SECRET_KEY = Path("/var/lib/tacacsgui/session-key").read_bytes()
SQLALCHEMY_DATABASE_URI = "mysql://www-data@localhost/tacacsgui?unix_socket=/run/mysqld/mysqld.sock"
SQLALCHEMY_TRACK_MODIFICATIONS = False
SQLALCHEMY_ENGINE_OPTIONS = {"pool_pre_ping": True}
