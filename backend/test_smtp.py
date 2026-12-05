
import os
import smtplib
from pathlib import Path
from dotenv import load_dotenv, find_dotenv

env_path = find_dotenv(usecwd=True)

if not env_path:
    print("ERROR: .env file not found.")
    raise SystemExit(1)

load_dotenv(env_path, override=True)

sender = os.getenv("SMTP_EMAIL", "").strip()
password = "".join(
    os.getenv("SMTP_PASSWORD", "").split()
)

print("Environment file found:", Path(env_path).name)
print("Sender configured:", bool(sender))
print("Sender domain:", sender.split("@")[-1] if "@" in sender else "Invalid")
print("Password loaded:", bool(password))
print("Password length:", len(password))

if not sender or not password:
    raise SystemExit("Missing SMTP credentials.")

try:
    with smtplib.SMTP_SSL(
        "smtp.gmail.com", 465, timeout=30
    ) as server:

        server.ehlo()
        print("SMTP connection successful.")

        server.login(sender, password)

        print("SUCCESS: Gmail authentication successful!")

except smtplib.SMTPAuthenticationError as e:
    print("AUTHENTICATION REJECTED:", e.smtp_code, e.smtp_error)

except smtplib.SMTPServerDisconnected as e:
    print("SERVER DISCONNECTED:", str(e))

except Exception as e:
    print("OTHER ERROR:", type(e).__name__, str(e))
