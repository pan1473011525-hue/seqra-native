# Windows LAN Network Discovery

## Purpose

Windows uses the same Seqra LAN server, pairing endpoint, and QR payload as macOS and iOS. This document fixes the advertised-address rule so the server UI, health check, QR code, and phone pairing never disagree.

## Address selection

`discover_local_network` is the only Windows source for `resolvedServerURL`.

1. Select an active private IPv4 address from a Wi-Fi adapter.
2. Fall back to an active private IPv4 address from an Ethernet adapter.
3. Reject loopback, VPN, utun, Docker, VMware, VirtualBox, Hyper-V, WSL, TAP/TUN, bridge, link-local `169.254.x.x`, and public IPv4 addresses.
4. Accept only RFC1918 ranges: `10.0.0.0/8`, `172.16.0.0/12`, and `192.168.0.0/16`.

The selected address and ignored interfaces are written to the application stderr log under `[SeqraLAN] Detected interfaces` for diagnosis.

## Single URL rule

For the default port, the selected address produces exactly one URL:

```text
resolvedServerURL = http://<private-lan-ip>:3100
```

The same value is used for the Windows sync page, health request, pairing request, QR payload, and iPhone connection. Advanced manual address entry is only a fallback and is not used by normal mobile pairing.

## Pairing compatibility

Windows asks the existing LAN server to generate a pairing code using:

```text
POST /api/v1/pairing/generate
{ "serverURL": "http://<private-lan-ip>:3100" }
```

The server returns the iOS-compatible QR JSON unchanged:

```json
{
  "app": "Seqra",
  "server": "http://192.168.x.x:3100",
  "pairingCode": "123456",
  "expiresAt": "ISO-8601"
}
```

iOS therefore scans the Windows QR code with the same parser it uses for macOS. Windows does not introduce an IP/port/token-specific payload.

## Service lifecycle

The Windows installer bundles the existing Node LAN server and a Windows Node runtime as Tauri resources. The sync page follows this order:

```text
Discover local address -> start server on 0.0.0.0:3100 -> health check resolvedServerURL -> show running -> generate pairing QR
```

Health success is required before the UI describes the service as available. Canvas items, canvas assets, theme, window state, and other local preferences remain outside all LAN requests.
