#!/usr/bin/env python3
"""Configure or inspect Invora's optional private HTTPS phone gateway."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import time
import webbrowser

ROOT = Path(__file__).resolve().parents[1]
COMPOSE = ["docker", "compose", "-f", str(ROOT / "deployment/phone-access.compose.yml")]


def inspect_status():
    result = subprocess.run(
        COMPOSE + ["exec", "-T", "gateway", "tailscale", "status", "--json"],
        capture_output=True, text=True, timeout=15,
    )
    try:
        return json.loads(result.stdout)
    except (ValueError, TypeError):
        return None


def show_status(status, open_login=False):
    if not status:
        print("Phone gateway is not ready. Start Docker and run this command with setup.")
        return 2
    state = status.get("BackendState", "Unknown")
    if state != "Running":
        print("Private connection status: " + state)
        login_url = status.get("AuthURL", "")
        if login_url.startswith("https://login.tailscale.com/"):
            print("Sign in using the same Tailscale account as your phone:")
            print(login_url)
            if open_login:
                webbrowser.open(login_url)
        else:
            print("The device may need approval in your Tailscale admin console.")
        print("After approval, run this command with status again.")
        return 2
    name = (status.get("Self") or {}).get("DNSName", "").rstrip(".")
    if not name.endswith(".ts.net"):
        print("Connected, but a private DNS name is not available. Enable MagicDNS in Tailscale.")
        return 2
    if name not in (status.get("CertDomains") or []):
        print("Connected. Open https://login.tailscale.com/admin/dns in this device's Tailscale account.")
        print("Under HTTPS Certificates, choose Enable HTTPS and complete its confirmation.")
        print("Check that MagicDNS is enabled and the selected network contains " + name + ".")
        print("Then run this command with status again. HTTPS is not verified yet.")
        return 2
    result = subprocess.run(
        COMPOSE + ["exec", "-T", "gateway", "tailscale", "serve", "status", "--json"],
        capture_output=True, text=True, timeout=15,
    )
    try:
        config = json.loads(result.stdout)
    except ValueError:
        config = {}
    handler = config.get("Web", {}).get(name + ":443", {}).get("Handlers", {}).get("/", {})
    https_enabled = config.get("TCP", {}).get("443", {}).get("HTTPS") is True
    if result.returncode or not https_enabled or handler.get("Proxy") != "http://web:8080":
        print("Connected, but the HTTPS proxy is not ready. Inspect the gateway logs.")
        return 2
    if any(config.get("AllowFunnel", {}).values()):
        print("Unexpected public Funnel setting detected. Review gateway configuration before use.")
        return 1
    url = "https://" + name
    print("Private HTTPS gateway is configured.")
    print("Shop server: " + url)
    print("Keep Tailscale connected on the phone and sign in to Invora normally.")
    print("Keep this computer awake with Docker and Invora running.")
    print("Phone connectivity and login still need to be checked on the phone.")
    output = ROOT / "artifacts/phone-access"
    output.mkdir(parents=True, exist_ok=True)
    (output / "shop-server.txt").write_text(url + "\n")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["setup", "status"], nargs="?", default="status")
    args = parser.parse_args()
    if args.action == "setup":
        subprocess.run(["docker", "info"], check=True, capture_output=True, timeout=20)
        network = subprocess.run(
            ["docker", "network", "inspect", "invora_internal"],
            capture_output=True, timeout=15,
        )
        if network.returncode:
            raise RuntimeError("Start the main Invora application first; its shop network is missing.")
        subprocess.run(COMPOSE + ["up", "-d"], check=True)
        for _ in range(15):
            status = inspect_status()
            if status and (status.get("AuthURL") or status.get("BackendState") == "Running"):
                return show_status(status, open_login=True)
            time.sleep(1)
    return show_status(inspect_status())


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print("Phone access needs attention: " + str(error), file=sys.stderr)
        sys.exit(1)
