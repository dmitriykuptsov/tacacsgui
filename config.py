# Statement for enabling the development environment
DEBUG = True

# Define the application directory
import os
BASE_DIR = os.path.abspath(os.path.dirname(__file__))

# Define the database 
SQLALCHEMY_DATABASE_URI = "mysql://root:NigAfDov@localhost/tacacsgui"
DATABASE_CONNECT_OPTIONS = {}

# Application threads. A common general assumption is
# using 2 per available processor cores - to handle
# incoming requests using one and performing background
# operations using the other.
THREADS_PER_PAGE = 2

# Set TACACSGUI_SECRET_KEY to share sessions across non-Docker workers and restarts.
SECRET_KEY = os.environ.get("TACACSGUI_SECRET_KEY") or os.urandom(32)
