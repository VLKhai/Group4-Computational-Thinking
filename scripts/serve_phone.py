"""Serve the API and the web app over HTTPS so a phone on the same Wi-Fi can use it.

    python scripts/serve_phone.py            # serve the last `flutter build web`
    python scripts/serve_phone.py --build    # rebuild the web app first

Phone browsers only allow the microphone on HTTPS pages, so this makes a self-signed
certificate for this computer's Wi-Fi address. The phone shows a warning the first time:
tap Advanced -> Proceed. Only run it on a network you trust: the API has no login.
"""

from __future__ import annotations

import argparse
import ipaddress
import shutil
import socket
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import uvicorn
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID

ROOT = Path(__file__).resolve().parents[1]
CERTS = ROOT / ".certs"
sys.path.insert(0, str(ROOT / "src"))


def lan_ip() -> str:
    """The address other devices on the Wi-Fi reach this computer at."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.connect(("8.8.8.8", 80))  # UDP: picks the outgoing interface, sends nothing
        return s.getsockname()[0]


def certificate(ip: str) -> tuple[Path, Path]:
    """A self-signed certificate for `ip`, reused while the address stays the same."""
    CERTS.mkdir(exist_ok=True)
    cert_path, key_path = CERTS / f"{ip}.pem", CERTS / f"{ip}.key"
    if cert_path.exists() and key_path.exists():
        return cert_path, key_path

    key = ec.generate_private_key(ec.SECP256R1())
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Finance Assistant (local)")])
    now = datetime.now(timezone.utc)
    cert = (
        x509.CertificateBuilder()
        .subject_name(name)
        .issuer_name(name)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(days=1))
        .not_valid_after(now + timedelta(days=365))
        .add_extension(
            x509.SubjectAlternativeName(
                [x509.IPAddress(ipaddress.ip_address(ip)), x509.DNSName("localhost")]
            ),
            critical=False,
        )
        .sign(key, hashes.SHA256())
    )
    cert_path.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    key_path.write_bytes(
        key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.TraditionalOpenSSL,
            serialization.NoEncryption(),
        )
    )
    return cert_path, key_path


def build_web() -> None:
    flutter = shutil.which("flutter")
    if flutter is None:
        sys.exit("Flutter is not on PATH. Install it, or build the web app on another machine.")
    subprocess.run([flutter, "build", "web", "--release"], cwd=ROOT / "mobile", check=True)


def warm_up_speech() -> None:
    """Load the speech model now, so the first voice note doesn't wait for it."""
    from finance_assistant.readers.voice import SpeechUnavailable, _model

    print("Loading the speech model (the first run downloads it)...")
    try:
        _model()
    except SpeechUnavailable as exc:
        print(f"  Voice notes will not work: {exc}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--build", action="store_true", help="run `flutter build web` first")
    parser.add_argument("--port", type=int, default=8443)
    args = parser.parse_args()

    if args.build:
        build_web()
    if not (ROOT / "mobile" / "build" / "web" / "index.html").exists():
        sys.exit("No web build found. Run with --build, or `flutter build web` in mobile/.")

    ip = lan_ip()
    cert_path, key_path = certificate(ip)
    warm_up_speech()
    print(f"\nOn your phone (same Wi-Fi), open:  https://{ip}:{args.port}")
    print("The first time, tap Advanced -> Proceed. If it doesn't load, allow Python through")
    print("the Windows firewall for private networks.\n")
    uvicorn.run(
        "finance_assistant.api:app",
        host="0.0.0.0",
        port=args.port,
        ssl_certfile=str(cert_path),
        ssl_keyfile=str(key_path),
    )


if __name__ == "__main__":
    main()
