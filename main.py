import os
from dotenv import load_dotenv

# Load settings (DB credentials, secret key) from .env before the app modules read them
load_dotenv()

from flask import Flask
from app.routes import configure_routes
from app.doctor_routes import configure_doctor_routes

app = Flask(__name__)

# Set a secret key for session management.
# Use an environment variable in production for better security.
app.secret_key = os.environ.get("FLASK_SECRET_KEY", "a_default_development_secret_key_change_me")

# Configure routes
configure_routes(app)
configure_doctor_routes(app)


if __name__ == '__main__':
    # Set FLASK_DEBUG=0 in production
    app.run(host='0.0.0.0', port=5000, debug=os.environ.get("FLASK_DEBUG", "1") == "1")
