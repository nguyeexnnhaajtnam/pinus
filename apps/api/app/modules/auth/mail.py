"""Sends account messages over SMTP."""

import asyncio
import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.core.settings import Settings

logger = logging.getLogger("uvicorn.error")

CODE = "{code} is your Pinus code. It expires in {minutes} minutes.\n\n"
MESSAGES = {
    "verify": (
        "Confirm your email for Pinus",
        CODE + "Enter it in the app where you signed up. If you did not sign up, "
        "ignore this message and do not share the code.\n",
    ),
    "reset": (
        "Reset your Pinus password",
        CODE + "Enter it in the app where you asked to reset your password. If you "
        "did not ask, ignore this message and do not share the code.\n",
    ),
    "deletion": (
        "Your Pinus account will be deleted",
        (
            "Your account will be deleted on {date}. To keep it, sign in to Pinus "
            "before then.\n"
        ),
    ),
    "exists": (
        "You already have a Pinus account",
        (
            "Someone tried to sign up for Pinus with this address, which already has "
            "an account. If it was you, open Pinus and sign in, or reset your "
            "password. Otherwise you can ignore this message.\n"
        ),
    ),
    "google": (
        "Your Pinus account uses Google",
        (
            "Your Pinus account signs in with Google and has no password. Open Pinus "
            "and choose Continue with Google. If you did not ask for this, you can "
            "ignore this message.\n"
        ),
    ),
}


class Mailer:
    def __init__(self, settings: Settings):
        self.settings = settings

    async def send(self, kind: str, address: str, **values) -> None:
        """Delivers after the response. A failure is logged and can be resent."""
        try:
            await asyncio.to_thread(self._deliver, kind, address, values)
        except (OSError, smtplib.SMTPException) as exc:
            # The exception text can contain the address.
            logger.error("Account email failed: %s (%s)", kind, type(exc).__name__)

    def _deliver(self, kind: str, address: str, values: dict) -> None:
        config = self.settings
        subject, body = MESSAGES[kind]
        message = EmailMessage()
        message["From"], message["To"] = config.smtp_sender, address
        message["Subject"] = subject
        message.set_content(body.format(**values))
        where = {"host": config.smtp_host, "port": config.smtp_port, "timeout": 10}
        if config.smtp_security == "tls":
            client = smtplib.SMTP_SSL(**where, context=ssl.create_default_context())
        else:
            client = smtplib.SMTP(**where)
        with client:
            if config.smtp_security == "starttls":
                client.starttls(context=ssl.create_default_context())
            if config.smtp_username:
                client.login(
                    config.smtp_username, config.smtp_password.get_secret_value()
                )
            client.send_message(message)
