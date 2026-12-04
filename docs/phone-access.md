# Private phone access

Invora's Android APK needs a reachable HTTPS shop server. `localhost` on a phone
means that phone, not the shop computer. The normal desktop server remains at
`http://127.0.0.1:8080` on the shop computer.

The optional `deployment/phone-access.compose.yml` runs a separate, private
Tailscale gateway for the existing Docker stack on Mac or Windows. It publishes
no host ports, uses userspace networking without privileged mode, and forwards
private HTTPS requests to the existing web gateway. Tailscale Funnel is disabled.
It does not move, restore or replace the shop database or document volumes.

## First setup

1. Start Docker and Invora on the shop computer.
2. Install Tailscale on the phone and connect using the shop's chosen Tailscale
   account. Enrol only approved devices and users into that private network.
3. From the project folder, run `python3 scripts/phone-access.py setup` (use
   `py scripts/phone-access.py setup` on Windows). Complete the account sign-in
   in the browser that opens. No authentication key belongs in `.env` or chat.
   Alternatively, double-click `Configure-Invora-Phone.command` on Mac or
   `Configure-Invora-Phone.cmd` on Windows.
4. If prompted, enable MagicDNS and HTTPS certificates in the Tailscale DNS admin
   page. The certificate hostname is published in public certificate transparency
   logs; use a generic device name such as `invora-shop`, without customer details.
5. Run `python3 scripts/phone-access.py status`. Copy the reported **Shop server**
   HTTPS URL into Invora on the phone. The same address is saved to
   `artifacts/phone-access/shop-server.txt` once configuration is ready.
6. With Tailscale connected on the phone, first open `<shop-server>/health/ready`
   in its browser and confirm `Healthy`. Then sign in inside Invora using the
   existing owner/staff account. Test both shop Wi-Fi and mobile data if needed.

The helper's configured status checks the private connection and Serve mapping;
it does not claim a successful phone login or certificate handshake without an
actual phone test. If HTTPS is not enabled, setup is pending.

## Daily operation

The gateway uses `restart: unless-stopped`. Its identity is stored in the separate
`invora-phone-access_identity` Docker volume and survives container recreation.
After Docker starts, an already enrolled gateway resumes without another login
unless its key expires or access is revoked. Enable Docker Desktop's supported
start-at-login setting on the host. Keep the shop computer awake and online; sleep,
shutdown, lid closure, loss of internet, or stopping Docker interrupts phone access.
This gateway is not a hosted, always-on server or an offline phone database.

Check status with `python3 scripts/phone-access.py status`. If the main stack was
removed and recreated, run setup again after starting Invora so the gateway joins
its current network. Never delete Docker volumes to troubleshoot connectivity.

Stop only phone access with
`docker compose -f deployment/phone-access.compose.yml stop`.
Resume it with the setup command. Keep the identity volume private; it contains
device credentials. Do not include it in application releases or copy it into a
different customer's installation. Existing encrypted database/document backups
continue independently of this connection. A replacement gateway can be enrolled
after a restore without transferring its old Tailscale identity.

Official references: [Docker configuration](https://tailscale.com/docs/features/containers/docker/docker-params),
[Serve](https://tailscale.com/docs/features/tailscale-serve), and
[HTTPS certificates](https://tailscale.com/docs/how-to/set-up-https-certificates).
