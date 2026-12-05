# Network Evolution Project

This repository documents and automates the evolution of a home/lab network toward a more professional, maintainable setup.

## Main Purpose

Build the network step by step into a cleaner and more professional architecture, while keeping operations simple and safe.

Current high-level approach:
- **Room A router (ISP edge)** handles WAN, NAT, and Internet-facing firewalling.
- **Room B router (rack side)** handles internal routing/firewalling for rack networks.
- **Managed switch in the rack** provides VLAN-based segmentation for servers and other devices.

## Current Migration Status

Completed:
- [x] Disabled legacy chained NAT path to backend transit IP (`172.26.40.2`) on ISP.
- [x] Disabled legacy backend `dstnat` publish rules from `UPLINK-A`.
- [x] Moved WAN publishing on ISP to VLAN20 (ports `443` and `4000`); target is now the Envoy Public Gateway at `172.26.20.37`.
- [x] Added/cleaned static routes on ISP to Room B networks via `172.26.40.2`:
  - `172.26.10.0/24`
  - `172.26.20.0/24`
  - `172.26.30.0/24`
  - `172.26.32.0/24`
- [x] Created backend VLAN L3 gateways and DHCP scopes:
  - VLAN10 MGMT (`172.26.10.1/24`)
  - VLAN20 SERVERS (`172.26.20.1/24`)
  - VLAN30 USERS (`172.26.30.1/24`)
- [x] Fixed overlapping subnet issue on ISP router (changed from `/19` to `/24`).
- [x] Added firewall rules on backend router to allow ISP network traffic to VLANs.
- [x] Backend LAG to managed switch (`LAG-SWITCH-V2`, `balance-xor`, ether7–10).
- [x] Bridge VLAN filtering on backend (`BRIDGE-LAN`) with tagged trunk on LAG.
- [x] Configured MetalLB BGP backend on router: instance AS 64512, 3 eBGP peers to K8s nodes, input filter for `172.26.20.32/27`, firewall rule for TCP 179.

Pending:
- [ ] Disable backend `srcnat masquerade` on `UPLINK-A` (still active → double NAT today).
- [ ] Access port assignment / validation per VLAN on managed switch.
- [ ] Inter-VLAN firewall policy (default deny + explicit allow rules).
- [ ] Gradual server/client migration from legacy subnet (`172.26.32.0/24`) to VLANs.
- [x] Align ISP DHCP pool ranges with `/24` network (fixed 2026-09-29; pool now `172.26.0.2-172.26.0.254`).
- [x] Relocate Epson printer from legacy `172.26.32.130` to ISP LAN `172.26.0.130` (DHCP reservation moved 2026-09-29; restart printer to take effect).

## Live Topology Snapshot (Latest Router Exports)

Source: `config/sanitized/*-20261205-201631.sanitized.rsc`

```mermaid
flowchart TB
    subgraph WAN["WAN edge"]
        I[Internet]
        ONT[ONT / ISP fiber]
        I --- ONT
    end

    subgraph RoomA["Room A — ISP Router RB4011 Internet Router"]
        DIGI["PPPoE Digi\nvia VLAN_DIGI id 20 on WAN ether1\nadd-default-route"]
        A["ISP Router\nidentity: Internet Router"]
        ETHB["ETH-BRIDGE\n172.26.0.1/24\nDHCP + DNS"]
        A4["ether4\n172.26.40.1/30\nLink to Router B"]
        ONT --> DIGI --> A
        A --- ETHB
        A --- A4
        LAN0["Room A LAN clients\n172.26.0.0/24\nether2,3,5–10 on bridge"]
        ETHB --- LAN0
        PI["pi.martinez-saweczko.es\n172.26.0.25"]
        ETHB --- PI
    end

    subgraph Transit["Transit link /30"]
        T["172.26.40.0/30\nA: 172.26.40.1 ↔ B: 172.26.40.2"]
    end

    subgraph RoomB["Room B — Backend Router RB4011 MikroRouter"]
        B["Backend Router\nidentity: MikroRouter"]
        UA["UPLINK-A ether1\n172.26.40.2/30\ndefault GW 172.26.40.1"]
        BL["BRIDGE-LAN\nvlan-filtering=yes\n172.26.32.1/24 legacy"]
        V10["VLAN10-MGMT\n172.26.10.1/24\nDHCP 10.100–10.254"]
        V20["VLAN20-SERVERS\n172.26.20.1/24\nDHCP 20.100–20.254"]
        V30["VLAN30-USERS\n172.26.30.1/24\nDHCP 30.100–30.254"]
        LAG["LAG-SWITCH-V2\nbalance-xor\nslaves ether7–10\ntagged trunk 10,20,30"]
        E2["ether2/3 access\nPVID 10 untagged"]
        E5["ether5 access\nPVID 20 untagged"]
        B --- UA
        B --- BL
        BL --- V10
        BL --- V20
        BL --- V30
        BL --- LAG
        BL --- E2
        BL --- E5
    end

    subgraph Switch["Managed switch"]
        SW["Switch L2\nMGMT 172.26.10.250"]
        SW10["VLAN 10 access ports"]
        SW20["VLAN 20 access ports"]
        SW30["VLAN 30 access ports"]
        SW --- SW10
        SW --- SW20
        SW --- SW30
    end

    subgraph VPN["WireGuard VPN"]
        WG["VPN Client\n172.26.50.2/32\nsplit tunnel 172.26.0.0/16"]
    end

    subgraph Hosts["Key hosts"]
        WEB["Envoy Public Gateway\n172.26.20.37\nWAN publish target"]
        SRV["Server\n172.26.20.249 (DNS record)\nDNS: server, registry,\nperiodico, impresora"]
        LEG["Legacy / PXE path\n172.26.32.250 next-server\nleases e.g. .240"]
    end

    A4 --> T --> UA
    LAG --> SW
    SW20 --> WEB
    SW20 --> SRV
    BL -.-> LEG

    I -->|"WireGuard UDP 51820\ndst-nat → 172.26.40.2"| WG
    WG -.->|"VPN tunnel\nwg0 172.26.50.1/24"| B
    DIGI -->|"dst-nat WAN TCP 443,4000\n→ 172.26.20.37:443"| WEB
    A -->|"static routes via 172.26.40.2"| V10
    A -->|"static routes via 172.26.40.2"| V20
    A -->|"static routes via 172.26.40.2"| V30
    A -->|"static route via 172.26.40.2"| BL

    classDef edge fill:#1f2937,color:#fff,stroke:#60a5fa,stroke-width:2px;
    classDef router fill:#0b3d2e,color:#fff,stroke:#34d399,stroke-width:2px;
    classDef net fill:#172554,color:#fff,stroke:#60a5fa,stroke-width:1.5px;
    classDef host fill:#3f1d2e,color:#fff,stroke:#f472b6,stroke-width:1.5px;
    classDef switch fill:#3a2e0b,color:#fff,stroke:#fbbf24,stroke-width:1.5px;
    classDef lag fill:#422006,color:#fff,stroke:#fb923c,stroke-width:1.5px;

    class I,ONT,DIGI edge;
    class A,B,ETHB,A4,UA,BL router;
    class V10,V20,V30,LAN0,T net;
    class WEB,SRV,LEG,PI host;
    class SW,SW10,SW20,SW30 switch;
    class LAG,E2,E5 lag;
    class WG net;
```

### Addressing & L3 summary

| Segment | CIDR | Gateway / device | Notes |
|--------|------|------------------|--------|
| Room A LAN | `172.26.0.0/24` | ISP `172.26.0.1` on `ETH-BRIDGE` | DHCP + DNS on ISP |
| Transit A↔B | `172.26.40.0/30` | A `ether4` / B `UPLINK-A` | Point-to-point |
| VLAN10 MGMT | `172.26.10.0/24` | Backend `172.26.10.1` | Switch MGMT `172.26.10.250` |
| VLAN20 SERVERS | `172.26.20.0/24` | Backend `172.26.20.1` | WAN publish target `.254` |
| VLAN30 USERS | `172.26.30.0/24` | Backend `172.26.30.1` | |
| Legacy LAN | `172.26.32.0/24` | Backend `172.26.32.1` on `BRIDGE-LAN` | Still active |
| WireGuard VPN | `172.26.50.0/24` | Backend `wg0` `172.26.50.1` | Split tunnel, UDP `51820` |

### Routing & NAT (as of export)

| Item | State |
|------|--------|
| ISP default route | PPPoE `Digi` (`add-default-route=yes`) |
| ISP → rack nets | Static via `172.26.40.2` for `10/20/30/32/50` |
| ISP WAN dst-nat WireGuard | UDP `51820` → `172.26.40.2:51820` **active** |
| Backend default route | `0.0.0.0/0` → `172.26.40.1` |
| ISP edge NAT | `srcnat masquerade` out `Digi` **active** |
| ISP WAN dst-nat web | `443,4000` → `172.26.20.37:443` **active** |
| ISP legacy dst-nat to `172.26.40.2` / `172.26.32.250` | **disabled** |
| Backend `srcnat masquerade` out `UPLINK-A` | **still active** (double NAT) |
| Backend legacy `dstnat` from uplink | **disabled** |

### L2 / switch path (backend)

| Port / iface | Role |
|--------------|------|
| `UPLINK-A` (`ether1`) | To ISP `ether4` |
| `ether2`, `ether3` | Access VLAN10 (PVID 10) |
| `ether5` | Access VLAN20 (PVID 20) |
| `LAG-SWITCH-V2` (`ether7–10`, `balance-xor`) | Tagged trunk VLANs 10,20,30 to managed switch |

Notes from latest exports:
- WAN services publish to the Envoy Public Gateway `172.26.20.37` (MetalLB pool), not legacy `172.26.32.250`.
- Backend still masquerades toward ISP uplink — remove when pure routed path is fully trusted.
- Backend legacy `dstnat` rules remain present but disabled.
- ISP DHCP pool now aligned to `/24` (`172.26.0.2–172.26.0.254`); printer reservation moved to `172.26.0.130`.
- ISP DNS servers are internal `172.26.20.38` plus `8.8.8.8`; PPPoE peer DNS is not used.
- IP traffic-flow (ipfix) enabled on the ISP router, target `172.26.20.36`; SNMP enabled on both routers.

## Target Network Design (After Switch/VLAN Cutover)

```mermaid
flowchart TD
    I2[Internet] --> A2[Room A ISP Router\nWAN + single NAT + WAN firewall]
    A2 -->|Transit /30\n172.26.40.1 ↔ 172.26.40.2\nno NAT on backend| B2[Room B rack router\nInter-VLAN routing + LAN firewall]
    B2 -->|LAG trunk tagged 10,20,30\nbalance-xor or LACP| S2[Managed switch]
    S2 --> M2[VLAN 10 MGMT\n172.26.10.0/24]
    S2 --> V202[VLAN 20 SERVERS\n172.26.20.0/24]
    S2 --> U2[VLAN 30 USERS\n172.26.30.0/24]
    V202 --> W2[Published services\n172.26.20.37]

    classDef edge2 fill:#1f2937,color:#fff,stroke:#60a5fa,stroke-width:2px;
    classDef router2 fill:#0b3d2e,color:#fff,stroke:#34d399,stroke-width:2px;
    classDef switch2 fill:#3a2e0b,color:#fff,stroke:#fbbf24,stroke-width:1.5px;
    classDef vlan2 fill:#172554,color:#fff,stroke:#60a5fa,stroke-width:1.5px;
    classDef host2 fill:#3f1d2e,color:#fff,stroke:#f472b6,stroke-width:1.5px;

    class I2 edge2;
    class A2,B2 router2;
    class S2 switch2;
    class M2,V202,U2 vlan2;
    class W2 host2;
```

## Repository Structure

- `.github/instructions/mikrotik-backup.instructions.md`
  Workspace instructions for router backup automation context.
- `scripts/backup_mikrotik_configs.py`
  Pulls config exports from routers and produces sanitized versions.
- `config/raw/`
  Raw exports (sensitive, not tracked by git).
- `config/sanitized/`
  Sanitized exports intended for version control review.
- `.env`
  Local credentials file (ignored by git).

## Configuration Backup History

### 2026-07-20 21:12:12 UTC
**File:** `isp-20260720-211212.sanitized.rsc` / `backend-20260720-211212.sanitized.rsc`

**Changes Applied:**
1. **ISP Router Subnet Fix**: Changed ISP network from `/19` to `/24`
   - Previous: `172.26.0.1/19` (covered 172.26.0.0 – 172.26.31.255)
   - Current: `172.26.0.1/24` (covers only 172.26.0.0 – 172.26.0.255)
   - **Reason:** Overlapping netmask was preventing clients from routing to VLAN networks via gateway
   - **Impact:** Clients now correctly identify VLAN20, VLAN30, etc. as non-local and route through gateway

2. **Backend Router Firewall Rules Added**: Allow ISP network traffic to VLANs 20 & 30
   - Rule: `Allow from ISP to VLAN20 via uplink` (dst-address 172.26.20.0/24, in-interface UPLINK-A)
   - Rule: `Allow ISP network to VLAN20` (src 172.26.0.0/16 → dst 172.26.20.0/24)
   - Rule: `Allow from ISP to VLAN30 via uplink` (dst-address 172.26.30.0/24, in-interface UPLINK-A)
   - Rule: `Allow ISP network to VLAN30` (src 172.26.0.0/16 → dst 172.26.30.0/24)
   - **Reason:** Enable SSH and other services from ISP network to VLAN20/30 devices
   - **Impact:** Connectivity from ISP clients to VLAN20 devices (e.g., 172.26.20.254) now works

**Testing Verified:**
- ✅ `ping 172.26.20.254` from ISP client succeeds
- ✅ `ssh admin@172.26.20.254` from ISP client succeeds
- ✅ Backend router can ping VLAN20 devices directly

### 2026-08-05 20:10:09 UTC
**File:** `isp-20260805-201009.sanitized.rsc` / `backend-20260805-201009.sanitized.rsc`

**Changes Applied:**
1. **WireGuard VPN added on backend router**
   - Interface `wg0` with listen-port `51820` and VPN subnet `172.26.50.1/24`
   - Peers: `laptop` (`172.26.50.2/32`), `spare` (`172.26.50.3/32`)
   - Firewall rules added to allow WireGuard UDP and VPN traffic to internal networks
   - **Reason:** Enable secure remote access from outside the home network
   - **Impact:** VPN clients can reach ISP router, backend router, VLANs, and k8s nodes

2. **ISP router WireGuard port-forward and route**
   - dst-nat: WAN UDP `51820` → `172.26.40.2:51820`
   - Forward firewall rule to allow the NATed traffic
   - Static route: `172.26.50.0/24` via `172.26.40.2`
   - **Reason:** Route VPN return traffic back through the backend router

**Testing Verified:**
- ✅ WireGuard interface `wg0` running on backend router
- ✅ Firewall rules active on both routers (input + forward)
- ✅ ISP static route for VPN subnet present

### 2026-11-08 21:22:06 (local time)
**File:** `isp-20261108-212206.sanitized.rsc` / `backend-20261108-212206.sanitized.rsc`

**Changes since 2026-09-29:**
- **ISP:** WAN publish (`443,4000`) and its firewall rule moved from `172.26.20.249` to `172.26.20.37` (Envoy Public Gateway).
- **ISP:** DNS records added: `whatsappbot`, `pdf`, `claudeai`, `finanzas` (`172.26.20.34`); `kiosk`, `mentorium` (`172.26.20.37`).
- **ISP:** Packet sniffer settings added (filter `172.26.0.35/32`).
- **Backend:** No configuration changes.

### 2026-12-01 21:04:33 (local time)
**File:** `isp-20261201-210433.sanitized.rsc` / `backend-20261201-210433.sanitized.rsc`

**Changes since 2026-11-08 (server change):**
- **ISP:** DNS servers changed from `172.26.20.37,8.8.1.1` to `172.26.20.38,8.8.8.8`; PPPoE `use-peer-dns=yes` removed.
- **ISP:** DHCP reservations added: `172.26.0.31` (tiraled), `172.26.0.23`, `172.26.0.106`.
- **ISP:** DNS records added: `epaper` (`172.26.0.106`), `kiosko` (`172.26.20.37`), `tiraled` (`172.26.0.31`); comments added to k8s1/k8s2 records.
- **Backend:** `multipath=3` set on the `metallb` BGP instance.
- **Backend:** DHCP reservations removed for `172.26.20.249` (server) and `172.26.20.250` (Fedora).
- **Backend:** `172.26.20.246` reservation has a new client-id, and its comment is corrected to `k8s3`.

### 2026-12-01 22:12:12 (local time)
**File:** `isp-20261201-221212.sanitized.rsc` / `backend-20261201-221212.sanitized.rsc`

**Changes since 21:04:33:**
- **ISP:** NordVPN added (WireGuard `nordvpn`, routing table `via-nordvpn`, firewall, NAT, mangle and sync scripts). See [NordVPN on the ISP Router](#nordvpn-on-the-isp-router-step-by-step-guide).
- **ISP:** DHCP reservation added for `172.26.0.35` (Apple TV).
- **Backend:** No configuration changes.
- The IPTV hostname and `client-id` values were masked by hand in these two files.

### 2026-12-01 22:36:34 (local time)
**File:** `isp-20261201-223634.sanitized.rsc` / `backend-20261201-223634.sanitized.rsc`

**Changes since 22:12:12:**
- **ISP:** IPTV site filter removed (site list, sticker rule, two FastTrack rules, reference in `nordvpn-sync`). Only devices in `nordvpn-clients` use NordVPN.
- **Backend:** No configuration changes.
- The backup script now masks `client-id` values, which contain MAC addresses.

### 2026-12-02 19:50:39 (local time)
**File:** `isp-20261202-195039.sanitized.rsc` / `backend-20261202-195039.sanitized.rsc`

**Changes since 2026-12-01 22:36:34:**
- **ISP:** NordVPN automatic mode added: script and scheduler `nordvpn-auto`, which follow hayahora.futbol (Digi list). See [Automatic mode](#automatic-mode-follow-hayahorafutbol-added-2026-12-02).
- **ISP:** NordVPN was **on** at backup time (interface enabled, sticker rules enabled by `nordvpn-sync`).
- **ISP:** The Apple TV entry (`172.26.0.35`) in `nordvpn-clients` is **disabled**, so only the laptop uses NordVPN for now. This was changed by hand on the router, not by the automation.
- **Backend:** No configuration changes.

### 2026-12-03 08:15:18 (local time)
**File:** `isp-20261203-081518.sanitized.rsc` / `backend-20261203-081518.sanitized.rsc`

**Changes since 2026-12-02 19:50:39:**
- **ISP:** `nordvpn-auto` script fixed: it no longer keeps a counter between runs, and instead asks hayahora.futbol twice, 60 seconds apart, before switching off. See [Why the first version never switched off](#why-the-first-version-never-switched-off).
- **ISP:** Firewall rule "Log dropped WAN forward traffic" (`action=log`, prefix `WAN_FWD_DROP:`) removed; it flooded the router log.
- **ISP:** NordVPN was **off** at backup time (switched off automatically, sticker rules disabled by `nordvpn-sync`). The Apple TV entry in `nordvpn-clients` is still disabled.
- **Backend:** No configuration changes.

### 2026-12-05 20:16:31 (local time)
**File:** `isp-20261205-201631.sanitized.rsc` / `backend-20261205-201631.sanitized.rsc`

**Changes since 2026-12-03 08:15:18:**
- **ISP:** WhatsApp notifications added: new script `nordvpn-notify`, started in the background by `nordvpn-sync` when the tunnel goes up or down. See [`nordvpn-notify`](#nordvpn-notify-whatsapp-message).
- **ISP:** NordVPN was **on** at backup time (switched on automatically at 18:13 by `nordvpn-auto`). The Apple TV entry in `nordvpn-clients` is still disabled.
- **Backend:** No configuration changes.
- The backup script now masks phone numbers (`__REDACTED_PHONE__`).

---

## WireGuard VPN

A WireGuard VPN is configured on the **backend router** to allow secure remote access from laptops or mobile devices outside the home network.

### VPN Design

| Parameter | Value |
|-----------|-------|
| VPN subnet | `172.26.50.0/24` |
| Backend wg0 | `172.26.50.1/24`, port `51820` |
| Peer 1 (laptop) | `172.26.50.2/32` |
| Peer 2 (spare) | `172.26.50.3/32` |
| Endpoint | `martinezsaweczko.ddnsfree.com:51820` |
| Tunnel mode | **Split tunnel** (`AllowedIPs = 172.26.0.0/16`) |
| DNS over VPN | `172.26.0.1` (resolves internal names) |

### What You Can Reach via VPN

Once connected, the VPN client has access to:
- **ISP router:** `172.26.0.1` (SSH, Webfig, Winbox)
- **Backend router:** `172.26.32.1`, `172.26.10.1`, `172.26.20.1`, `172.26.30.1`
- **K8s nodes:** `172.26.20.248`–`172.26.20.246` and `172.26.10.248`–`172.26.10.246`
- **Server / services:** `172.26.20.249`, MetalLB pool `172.26.20.32/27`
- **Any other internal host** by IP or DNS name (e.g., `k8s1.martinez-saweczko.es`)

### Router Configuration Summary

**Backend Router:**
- WireGuard interface `wg0` listens on UDP `51820`
- Firewall `input`: allow UDP `51820`; allow `172.26.50.0/24` to router
- Firewall `forward`: allow `172.26.50.0/24` ↔ `172.26.0.0/16`

**ISP Router:**
- `dst-nat`: WAN UDP `51820` → `172.26.40.2:51820`
- Firewall `forward`: allow NATed WireGuard traffic to backend
- Static route: `172.26.50.0/24` via `172.26.40.2`

### Client Setup

Client config files are stored in `wireguard/clients/` (ignored by git, contains private keys).

Example `laptop.conf`:

```ini
[Interface]
Address = 172.26.50.2/24
DNS = 172.26.0.1

[Peer]
PublicKey = <backend-router-public-key>
AllowedIPs = 172.26.0.0/16
Endpoint = martinezsaweczko.ddnsfree.com:51820
PersistentKeepalive = 25
```

Import the `.conf` file into the WireGuard app on your laptop/phone, then toggle the tunnel on.

### Security Notes

- Private keys are **never committed** to git (stored in `wireguard/`, added to `.gitignore`).
- Peer public keys are non-sensitive and appear in sanitized exports.
- If a private key is ever exposed, remove the peer from the router and regenerate a new keypair.
- The VPN uses a **split tunnel**: only `172.26.0.0/16` traffic flows through the VPN; all other internet traffic stays direct.

---

## MetalLB BGP Backend

The K8s cluster (nodes `172.26.20.248`, `.247`, `.246`) advertises its LoadBalancer service pool to the backend router via **BGP**. This replaces Layer-2 ARP-based MetalLB with a routed approach that works across the VLAN20 gateway.

### Design

| Parameter | Value |
|-----------|-------|
| Local AS (router) | 64512 |
| Remote AS (K8s / MetalLB) | 64513 |
| Router listen IP | 172.26.20.1 |
| MetalLB pool | 172.26.20.32/27 |
| Peers | k8s1 (172.26.20.248), k8s2 (172.26.20.247), k8s3 (172.26.20.246) |

### Router-side config (Backend)

```rsc
# BGP instance & template
/routing bgp instance add name=metallb as=64512 multipath=3
/routing bgp template add name=metallb as=64512 output.network=metallb-out

# Output filter: prevent router from advertising its own routes to K8s
/routing filter rule add chain=metallb-out rule="reject"

# Peers
/routing bgp connection add name=peer-k8s1 template=metallb instance=metallb remote.address=172.26.20.248 remote.as=64513 local.address=172.26.20.1 local.role=ebgp
/routing bgp connection add name=peer-k8s2 template=metallb instance=metallb remote.address=172.26.20.247 remote.as=64513 local.address=172.26.20.1 local.role=ebgp
/routing bgp connection add name=peer-k8s3 template=metallb instance=metallb remote.address=172.26.20.246 remote.as=64513 local.address=172.26.20.1 local.role=ebgp

# Input filter: only accept MetalLB pool
/routing filter rule add chain=metallb-in rule="if ( dst in 172.26.20.32/27 ) { accept } else { reject }"

# Apply filter
/routing bgp connection set peer-k8s1 input.filter=metallb-in
/routing bgp connection set peer-k8s2 input.filter=metallb-in
/routing bgp connection set peer-k8s3 input.filter=metallb-in

# Firewall
/ip firewall filter add chain=input protocol=tcp dst-port=179 src-address=172.26.20.0/24 action=accept place-before=6 comment="Allow BGP from k8s nodes"
```

### Notes & caveats

- **Router-ID**: ROS 7.23.2 does not accept `router-id` on the BGP template in this build. The dynamic routing-id (`172.26.50.1` from `wg0`) is used as the BGP router-id. This is functionally fine for eBGP peering inside the lab.
- **ECMP**: The `metallb` BGP instance has `multipath=3` (one path per K8s node). Verify with `/ip route print detail where dst-address in 172.26.20.32/27`.
- **ISP dst-nat**: WAN `443`/`4000` points to the Envoy Public Gateway at `172.26.20.37`, inside the MetalLB pool.

### Verification commands

```rsc
/routing bgp connection print detail
/routing bgp session print
/ip route print detail where dst-address in 172.26.20.32/27
```

---

## NordVPN on the ISP Router (step-by-step guide)

This section explains, without assuming networking knowledge, how NordVPN was set up on the ISP router (`172.26.0.1`) on 2026-12-01, what every command does, and how to use it.

> **Privacy:** this repository is public. Private keys, the IPTV hostname and device identifiers are replaced with placeholders such as `<NORDVPN_PRIVATE_KEY>` and `<IPTV_HOSTNAME>`. Never commit the real values.

### What it does, in plain words

Normally everything at home leaves through one door, the **Digi** connection. NordVPN adds a second door: an encrypted **tunnel** to a server in Zurich, so websites see a visitor from Switzerland.

The router decides which door each device uses:

| Who | VPN **on** | VPN **off** |
|-----|------------|-------------|
| Laptop `172.26.0.23` | All internet traffic via Zurich | Digi |
| Apple TV `172.26.0.35` | All internet traffic via Zurich | Digi |
| Any other device | Digi | Digi |
| Traffic inside the house (`172.26.x.x`) | Direct | Direct |

```mermaid
flowchart LR
    D["Laptop / Apple TV"] --> R{"ISP router:<br/>is nordvpn on?"}
    O["Other devices"] --> R
    R -->|"on: chosen devices"| T["NordVPN tunnel<br/>Zurich"]
    R -->|"everything else,<br/>or VPN off"| G["Digi"]
    T --> I[Internet]
    G --> I
```

### Automatic mode: follow hayahora.futbol (added 2026-12-02)

During football matches, LaLiga makes Spanish providers block shared Cloudflare addresses. That also breaks unrelated sites and streams. The website [hayahora.futbol](https://hayahora.futbol/) answers the question "is there football (blocking) right now?" with **Sí** or **No**.

Since 2026-12-02 the router **switches NordVPN by itself** using that answer:

| hayahora.futbol says | What the router does |
|----------------------|----------------------|
| **Sí** (Digi is blocking) | Turns NordVPN **on**, within 2 minutes |
| **No** twice, 60 seconds apart | Turns NordVPN **off**, within about 3 minutes after the blocking ends |
| Site does not answer | Changes **nothing**, writes a warning in the log |

How it reads the answer: the web page itself draws "Sí/No" with JavaScript, which a router cannot run. The same site publishes a plain text file per provider. The router reads the **Digi** one:

```
https://hayahora.futbol/estado/blocked-digi.txt
```

- **It lists IP addresses** (for example `104.16.93.114`, one per line) while Digi is blocking them. That means **Sí**.
- **It is empty** when nothing is blocked. That means **No**.

The site is not behind Cloudflare, so the blocking cannot stop the router from reading it.

Two pieces do the work (details in [The scripts](#the-scripts)):

- the **scheduler** `nordvpn-auto` runs every 2 minutes, and again after every reboot;
- the **script** `nordvpn-auto` reads the file and presses the same on/off buttons as `nordvpn-on` / `nordvpn-off`. Moving the laptop and Apple TV between NordVPN and Digi is still done by `nordvpn-sync`, unchanged.

```mermaid
flowchart LR
    S["Scheduler<br/>every 2 min"] --> A["nordvpn-auto<br/>reads blocked-digi.txt"]
    A -->|"addresses listed (Sí)"| ON["nordvpn-on"]
    A -->|"empty twice (No)"| OFF["nordvpn-off"]
    A -->|"site down"| N["no change"]
    ON --> Y["nordvpn-sync moves<br/>laptop + Apple TV"]
    OFF --> Y
```

**The scheduler is the master switch:**

| You want | Command |
|----------|---------|
| Automatic mode (default) | `/system scheduler enable nordvpn-auto` |
| Control it by hand | `/system scheduler disable nordvpn-auto`, then use `nordvpn-on` / `nordvpn-off` |
| See what it did | `/log print where message~"nordvpn-auto:"` |

While automatic mode is on, a manual switch is undone at the next check (at most 2 minutes later). So disable the scheduler first if you want to decide yourself.

### WhatsApp notifications

Since 2026-12-05, every time NordVPN connects or disconnects (automatically or by hand) the router sends a WhatsApp message through the home bot: **🔒 conectado** (only after the server has really answered), **🔓 desconectado**, or **⚠️ activado, pero el servidor no responde**. See [`nordvpn-notify`](#nordvpn-notify-whatsapp-message).

### Everyday use

With [automatic mode](#automatic-mode-follow-hayahorafutbol-added-2026-12-02) on, nothing needs to be done. To switch by hand, first disable the `nordvpn-auto` scheduler, then:

1. **Stop the video** that is playing.
2. Turn the VPN on or off, either way:
   - **WinBox / WebFig:** open *WireGuard*, select `nordvpn`, press *Enable* or *Disable*.
   - **Command:**
     ```bash
     ssh admin@172.26.0.1 "/system script run nordvpn-on"
     ssh admin@172.26.0.1 "/system script run nordvpn-off"
     ```
3. Wait about **5 seconds**, then start the video again. On the Apple TV, close and reopen the app (or restart it).

To see which door the laptop is using, run this on it and look at `loc=` (`CH` = Switzerland, `ES` = Digi):

```bash
curl -4 https://www.cloudflare.com/cdn-cgi/trace
```

### Small glossary

| Word | Meaning |
|------|---------|
| **WireGuard** | The technology that builds the encrypted tunnel. NordVPN calls its version NordLynx. |
| **Interface** | A door of the router. `Digi` and `nordvpn` are both interfaces. |
| **Peer** | The server at the other end of the tunnel. |
| **Private / public key** | Private = your secret key, never shared. Public = the server's padlock, safe to share. |
| **Route / routing table** | Directions that say which door to use. A table is a separate page of directions. |
| **Address list** | A named list of devices or websites. |
| **Mangle / mark** | Putting a sticker on traffic so that the router treats it differently later. |
| **NAT / masquerade** | Replacing the device's private address with the door's address on the way out. |
| **FastTrack** | A router shortcut that makes traffic faster by skipping checks, including the stickers. |
| **Connection tracking** | The router's memory of every open conversation. |

### How the pieces fit together

1. A device opens a **new connection**.
2. If the device is in `nordvpn-clients`, the connection gets the sticker `nordall`.
3. Traffic with that sticker uses the `via-nordvpn` directions.
4. Those directions lead to the tunnel. If the tunnel is off, a backup direction leads to Digi.
5. `nordvpn-sync` checks every 3 seconds whether the tunnel is on and enables or disables the sticker rules.

### Full setup, command by command

These commands rebuild the **final** configuration. They are the cleaned-up result: the real work was done in several stages, described in [What was done, in order](#what-was-done-in-order). Run them in *WinBox → New Terminal* or after `ssh admin@172.26.0.1`.

#### Step 0: save a copy first

```bash
./scripts/backup_mikrotik_configs.py
```

*Why:* if something goes wrong, the previous configuration can be consulted. Raw exports contain secrets and stay on this computer.

#### Step 1: create the tunnel

```rsc
/interface wireguard add name=nordvpn mtu=1420 disabled=yes private-key="<NORDVPN_PRIVATE_KEY>" comment="NordVPN"
/ip address add address=10.5.0.2/32 interface=nordvpn comment="NordVPN"
```

- The first line creates the new door, **switched off** so that nothing changes yet. The private key is the `nordlynx_private_key` of the NordVPN account.
- The second line gives it an address. `10.5.0.2` is the one NordVPN uses for WireGuard.
- `mtu=1420` is the largest package that fits in the tunnel.

#### Step 2: say which NordVPN server to use

```rsc
/interface wireguard peers add interface=nordvpn name=nord-ch476 public-key="OGC/9pSWiALx6wHVNxzRiYQQrAxr2TzXBmngFmyR9ws=" endpoint-address=86.104.249.177 endpoint-port=51820 allowed-address=0.0.0.0/0 persistent-keepalive=25s comment="NordVPN ch476.nordvpn.com (Zurich)"
```

- `endpoint-address` is the server's location and `public-key` is its padlock. **They must belong to the same server.**
- `allowed-address=0.0.0.0/0` allows any website inside the tunnel. It does **not** send all traffic there.
- `persistent-keepalive=25s` sends a small "I'm still here" signal.

#### Step 3: create separate directions

```rsc
/routing table add name=via-nordvpn fib comment="NordVPN"
/ip route add dst-address=0.0.0.0/0 gateway=nordvpn routing-table=via-nordvpn comment="NordVPN"
/ip route add dst-address=0.0.0.0/0 gateway=Digi routing-table=via-nordvpn distance=10 comment="NordVPN: fallback to Digi"
```

- A second page of directions, used only by traffic with the sticker.
- The first direction is the tunnel. The second is the backup: `distance=10` makes it less preferred, so it is used only when the tunnel interface is off.

#### Step 4: write down who uses the VPN

```rsc
/ip firewall address-list add list=nordvpn-clients address=172.26.0.23 comment="NordVPN: laptop"
/ip firewall address-list add list=nordvpn-clients address=172.26.0.35 comment="NordVPN: Apple TV"
```

- `nordvpn-clients`: devices that use the VPN for **everything**. They need a fixed IP (DHCP reservation).

#### Step 5: put the stickers on

```rsc
/ip firewall mangle add chain=forward action=change-mss new-mss=clamp-to-pmtu protocol=tcp tcp-flags=syn out-interface=nordvpn passthrough=yes comment="NordVPN: MSS clamp"
/ip firewall mangle add chain=prerouting action=mark-connection new-connection-mark=nordall passthrough=yes connection-state=new src-address-list=nordvpn-clients dst-address=!172.26.0.0/16 disabled=yes comment="NordVPN: mark laptop connections"
/ip firewall mangle add chain=prerouting action=mark-routing new-routing-mark=via-nordvpn passthrough=no connection-mark=nordall src-address=172.26.0.0/16 dst-address=!172.26.0.0/16 disabled=yes comment="NordVPN: route marked connections"
```

**The idea: a post office.** The router is a post office with two exits, **Digi** (the normal one) and **NordVPN** (the tunnel). Data travels in small envelopes called **packets**. A video takes thousands of them, all part of one conversation, called a **connection**. These rules put a sticker named `nordall` on the conversations of chosen devices and send those to NordVPN. The sticker exists only in the router's memory: websites never see it.

**Rule 1, `MSS clamp`:** *"When a conversation starts through the tunnel, tell the other side to send smaller pieces."* The tunnel puts each envelope inside another, encrypted one, which takes space. Without this rule, large envelopes can get lost and pages never finish loading.

| Part | Meaning |
|------|---------|
| `/ip firewall mangle add` | Add a rule to the section that labels or adjusts traffic |
| `chain=forward` | Traffic passing through the router |
| `out-interface=nordvpn` | Only if it leaves by the tunnel |
| `protocol=tcp` | Only TCP, used by most websites |
| `tcp-flags=syn` | Only the opening "hello", when sizes are agreed |
| `action=change-mss` | Change the maximum size announced in that hello |
| `new-mss=clamp-to-pmtu` | Work out the size that fits this path |
| `passthrough=yes` | Keep checking the next rules |

It chooses no traffic, so it can stay on all the time.

**Rule 2, `mark laptop connections`:** *"If a listed device starts a conversation with anything on the internet, put the sticker on it."* Despite its name, it covers every device in `nordvpn-clients`.

| Part | Meaning |
|------|---------|
| `chain=prerouting` | Do it as the envelope arrives, before the exit is chosen |
| `connection-state=new` | Only the first envelope of a new conversation, so a video already playing is not broken |
| `src-address-list=nordvpn-clients` | It comes from a device on that list |
| `dst-address=!172.26.0.0/16` | It does **not** go to another device at home (`!` means "not"). Otherwise, local printers and servers would be sent to the tunnel and fail |
| `action=mark-connection` | Put a sticker on the whole conversation |
| `new-connection-mark=nordall` | The sticker's name |
| `passthrough=yes` | Keep checking the next rules |
| `disabled=yes` | Created switched off; `nordvpn-sync` switches it on with the VPN |

**Rule 3, `route marked connections`:** *"If it has the sticker and is going out, use the NordVPN exit."* Rule 2 only puts the sticker on; this one acts on it.

| Part | Meaning |
|------|---------|
| `connection-mark=nordall` | Only conversations with the sticker |
| `src-address=172.26.0.0/16` | Only envelopes leaving home. Replies must go to the device, not back into the tunnel |
| `dst-address=!172.26.0.0/16` | Only if it goes to the internet |
| `action=mark-routing` | Choose which page of directions to use |
| `new-routing-mark=via-nordvpn` | Use the page from Step 3, which leads to the tunnel |
| `passthrough=no` | Decision made: skip the remaining rules in this group |
| `disabled=yes` | Created switched off; `nordvpn-sync` switches it on with the VPN |

**Examples with the VPN on:**

| What happens | Sticker? | Exit |
|--------------|----------|------|
| Laptop opens Google | Yes | Zurich |
| Apple TV opens Netflix | Yes | Zurich |
| iPad opens Google | No | Digi |
| Laptop connects to `172.26.20.249` | No | Direct, inside home |

**Do not rename** rules 2 and 3: the sync script finds them by their comment.

#### Step 6: protect the house and avoid the shortcut

```rsc
/ip firewall filter add chain=input action=drop connection-state=new in-interface=nordvpn comment="NordVPN: drop new from tunnel to router"
/ip firewall filter add chain=forward action=drop connection-state=new in-interface=nordvpn place-before=[find where action=fasttrack-connection and !dynamic] comment="NordVPN: drop new from tunnel to LAN"
/ip firewall filter add chain=forward action=accept connection-state=established,related connection-mark=nordall place-before=[find where action=fasttrack-connection and !dynamic] comment="NordVPN: bypass fasttrack (marked)"
```

**The idea: a security guard.** The firewall is a guard who reads instructions from top to bottom. The first one that says "let it in" (`accept`) or "throw it away" (`drop`) decides, and the guard stops reading.

| Word | Meaning |
|------|---------|
| `chain=input` | Envelopes addressed to the router itself |
| `chain=forward` | Envelopes passing through, to or from devices |
| `connection-state=new` | Someone is starting a conversation |
| `established` | Part of a conversation already going on |
| `related` | Connected to an existing one, such as an error message about it |
| `in-interface=nordvpn` | It came in through the tunnel |

**Job 1: lock the door from outside (rules 1 and 2).**

- **Rule 1, `drop new from tunnel to router`:** nobody in the tunnel can start a conversation with the router, for example to open its login page.
- **Rule 2, `drop new from tunnel to LAN`:** nobody in the tunnel can start a conversation with a device at home.
- **Why:** the existing rules block strangers only at the Digi door. The tunnel is a new door and needs its own lock.
- **Browsing still works:** only `new` conversations coming **from** the tunnel are dropped. Replies to conversations started at home are `established`.

**Job 2: do not take the shortcut (rule 3, `bypass fasttrack (marked)`).** FastTrack sends established conversations down a fast lane that skips most checks, including the stickers:

| | Without this rule | With this rule |
|---|---------------------|------------------|
| First envelope | Sent to NordVPN | Sent to NordVPN |
| Later envelopes | Fast lane: skip the stickers and try to leave by Digi | Checked and sent to NordVPN |
| Result | The connection breaks | It works |

It says "let any conversation with the sticker (`connection-mark=nordall`) through the normal way", so the guard never reaches the FastTrack instruction. The sticker belongs to the whole conversation, so one rule covers both directions.

**Why the order matters:** `place-before=[find where action=fasttrack-connection and !dynamic]` means "put this rule **above** the FastTrack rule" (`!dynamic` ignores those the router creates itself). Below it, rule 3 would be read too late. Rule 1 does not need it, because FastTrack is in the `forward` list and rule 1 is in `input`.

These rules do not choose who uses the VPN, so they can stay enabled when it is off.

#### Step 7: share the tunnel's address

```rsc
/ip firewall nat add chain=srcnat action=masquerade out-interface=nordvpn comment="NordVPN"
```

**The idea: the return address on an envelope.** NordVPN knows the router only by `10.5.0.2` and knows nothing about home addresses such as `172.26.0.23`. This rule replaces the return address on the way out. Without it, NordVPN would most likely discard the envelopes and could not deliver the replies: the tunnel would look connected but nothing would load.

| Step | Where | From | To |
|------|-------|------|----|
| 1 | Laptop → router | `172.26.0.23` | website |
| 2 | **Router → tunnel (this rule)** | **`10.5.0.2`** | website |
| 3 | NordVPN → website | Zurich address | website |
| 4 | Website → NordVPN | website | Zurich address |
| 5 | NordVPN → router | website | `10.5.0.2` |
| 6 | **Router → laptop** | website | **`172.26.0.23`** |

The router remembers who each conversation belongs to and undoes the change in step 6, so no second rule is needed for replies. This is also how several devices share one address.

| Part | Meaning |
|------|---------|
| `chain=srcnat` | Replace the source, meaning the return address |
| `action=masquerade` | Use whatever address the exit door has |
| `out-interface=nordvpn` | Only for traffic leaving through the tunnel |

Digi already had its own rule (`out-interface=Digi`). Each exit needs one because each has a different address. This rule does not choose what uses the VPN, and it does nothing while the VPN is off.

#### Step 8: create the scripts

See [The scripts](#the-scripts) below, then schedule the automatic one:

```rsc
/system scheduler add name=nordvpn-sync interval=3s policy=read,write,test on-event="/system script run nordvpn-sync" comment="NordVPN: follow interface state"
```

*Why:* a timer that runs the sync script every 3 seconds.

For automatic mode (added later, on 2026-12-02), create the `nordvpn-auto` script shown below and its timer:

```rsc
/system scheduler add name=nordvpn-auto interval=2m start-time=startup policy=read,write,test on-event="/system script run nordvpn-auto" comment="NordVPN: check hayahora.futbol every 2 minutes"
```

*Why:* checks hayahora.futbol every 2 minutes. `start-time=startup` makes it also run when the router boots.

### The scripts

The scripts live **on the router** (*System → Scripts*) and can be recreated with the commands below.

#### `nordvpn-on`: switch on

```rsc
/system script add name=nordvpn-on policy=read,write,test source={/interface wireguard enable [find where name="nordvpn"]}
```

Opens the tunnel door. `nordvpn-sync` does the rest.

#### `nordvpn-off`: switch off

```rsc
/system script add name=nordvpn-off policy=read,write,test source={/interface wireguard disable [find where name="nordvpn"]}
```

Closes the tunnel door.

#### `nordvpn-sync`: the automatic one

```rsc
/system script add name=nordvpn-sync policy=read,write,test source={
:local up [/interface get [find where name="nordvpn"] running]
:local off [/ip firewall mangle get [find where comment="NordVPN: mark laptop connections"] disabled]
:if ($up and $off) do={
  /ip firewall mangle enable [find where comment="NordVPN: mark laptop connections" or comment="NordVPN: route marked connections"]
  :log info "nordvpn-sync: tunnel up, new connections via NordVPN"
  :execute script={ :local f [:parse [/system script get nordvpn-notify source]]; $f state="up" }
}
:if ((!$up) and (!$off)) do={
  /ip firewall mangle disable [find where comment="NordVPN: mark laptop connections" or comment="NordVPN: route marked connections"]
  :foreach c in=[/ip firewall connection find where reply-dst-address~"^10.5.0.2" or connection-mark="nordall"] do={ :do { /ip firewall connection remove $c } on-error={} }
  :log info "nordvpn-sync: tunnel down, laptop via Digi"
  :execute script={ :local f [:parse [/system script get nordvpn-notify source]]; $f state="down" }
}
}
```

Line by line:

| Part | In plain words |
|------|----------------|
| `:local up ...` | "Is the tunnel door open?" |
| `:local off ...` | "Are the sticker rules switched off?" |
| `:if ($up and $off)` | **Just turned on:** enable the two sticker rules. Nothing is cut. |
| `:if ((!$up) and (!$off))` | **Just turned off:** disable the sticker rules and forget the tunnel's connections, so apps reconnect through Digi instead of hanging. |
| `on-error={}` | If a connection has already gone, carry on. |
| `:log info` | Leaves a note in the router's log. |
| `:execute script={ ... }` | Added 2026-12-05. Starts [`nordvpn-notify`](#nordvpn-notify-whatsapp-message) **in the background** with `state="up"` or `state="down"`, so a slow or offline WhatsApp bot can never delay the switch. |

When nothing has changed, neither block runs.

#### `nordvpn-auto`: follow hayahora.futbol

Current version (fixed on 2026-12-03, see [the bug below](#why-the-first-version-never-switched-off)):

```rsc
/system script add name=nordvpn-auto policy=read,write,test comment="NordVPN: follow hayahora.futbol (Digi list)" source={
:local ask do={
  :local a ""
  :do {
    :local r [/tool fetch url="https://hayahora.futbol/estado/blocked-digi.txt" output=user as-value]
    :if (($r->"status") = "finished") do={
      :if ([:typeof [:find ($r->"data") "."]] = "num") do={ :set a "si" } else={ :set a "no" }
    }
  } on-error={ :log warning "nordvpn-auto: hayahora.futbol not reachable, no change" }
  :return $a
}
:local vpnOn (![/interface get [find where name="nordvpn"] disabled])
:local answer [$ask]
:if ($answer = "si" and !$vpnOn) do={
  /system script run nordvpn-on
  :log info "nordvpn-auto: hayahora says SI (Digi blocking) -> NordVPN ON"
}
:if ($answer = "no" and $vpnOn) do={
  :delay 60s
  :if ([$ask] = "no") do={
    /system script run nordvpn-off
    :log info "nordvpn-auto: hayahora says NO twice -> NordVPN OFF"
  }
}
}
```

Line by line:

| Part | In plain words |
|------|----------------|
| `:local ask do={ ... }` | Defines a small helper called `ask`: "go to hayahora.futbol and come back with **si**, **no**, or empty (don't know)". The script can then ask twice without repeating the code. |
| `:local a ""` | The answer starts **empty**, which means "don't know". |
| `:do { ... } on-error={ ... }` | "Try this. If it fails (no internet, site down, page missing), write a warning and carry on." The answer then stays empty and **nothing is switched**. |
| `/tool fetch url=... output=user as-value` | Download the Digi list and keep it in memory (`$r`) instead of saving a file. |
| `($r->"status") = "finished"` | Only trust the result if the download finished. |
| `:find ($r->"data") "."` | Search the downloaded text for a **dot**. Every IP address has dots. If one is found, `:find` gives its position (a number, for example `3`). If not, it gives **nothing**. |
| `[:typeof ...] = "num"` | Check only the *kind* of answer: a number means "a dot was found", so at least one address is listed → **si**; nothing → **no**. Looking for a dot, rather than checking whether the file is empty, avoids answering Sí because of an invisible line break. |
| `:return $a` | The helper hands its answer back. |
| `:local vpnOn (![... disabled])` | "Is the `nordvpn` interface switched on?" (`!` means *not*, so "not disabled" = on). |
| `:local answer [$ask]` | Ask the site once. |
| `:if ($answer = "si" and !$vpnOn)` | **Blocking and VPN off:** run `nordvpn-on` and write it in the log. |
| `:if ($answer = "no" and $vpnOn)` | **No blocking but VPN on:** wait **60 seconds** (`:delay 60s`) and ask again. Only if the second answer is also **no**, run `nordvpn-off`. This avoids switching off because of one odd answer around the end of a match. |

In every other case (VPN already right, or site not reachable) nothing happens.

#### Why the first version never switched off

The first version (2026-12-02) kept a **counter** of "No" answers between runs (`:global nordAutoNoCount`) and switched off when it reached 2. Run by hand over SSH it worked, but **when the scheduler runs a script on this router, it forgets its variables after every run**. So each run counted one "No", forgot it, and never reached 2. The night after it was installed, the blocking ended at 00:40 but the VPN stayed on until the fix the next morning.

This was found with small temporary test scripts run by the scheduler: the download worked, but the counter was always empty. The fix asks twice **within the same run**, 60 seconds apart, so nothing needs to be remembered. Right after the fix, the router switched NordVPN off by itself, as expected.

**Lesson:** on this router, scheduled scripts must not rely on `:global` variables to remember things between runs.

#### `nordvpn-notify`: WhatsApp message

Added on 2026-12-05. `nordvpn-sync` starts it every time the tunnel goes up or down: automatically, by hand, or after a reboot. It sends a message through the home WhatsApp bot (`whatsappbot.martinez-saweczko.es`, which the router reaches inside the house at `172.26.20.34`).

The messages look like this:

```
🔒 NordVPN conectado
Servidor: Zurich (ch476)
El portátil sale ahora a internet por Zurich.
05/12/2026 18:13
```
```
🔓 NordVPN desconectado
El portátil vuelve a salir por Digi.
06/12/2026 00:41
```
```
⚠️ NordVPN activado, pero el servidor Zurich (ch476) no responde.
El portátil no tiene internet hasta que se apague la VPN o se cambie de servidor.
05/12/2026 18:13
```

The server name and city come from the peer (`nord-ch476`, comment "... (Zurich)"), so they follow a server change. The devices come from the **enabled** entries of `nordvpn-clients` ("laptop" is written as "el portátil", other comments as they are), so re-enabling the Apple TV gives "El portátil y el Apple TV salen ...".

The phone number is written here as `<PHONE_NUMBER>`; the backup script masks it.

```rsc
/system script add name=nordvpn-notify policy=read,write,test comment="NordVPN: WhatsApp message on connect/disconnect" source={
:local phone "<PHONE_NUMBER>"
:local url "https://whatsappbot.martinez-saweczko.es/api/v1/notifications"
:local d [/system clock get date]
:local stamp ([:pick $d 8 10] . "/" . [:pick $d 5 7] . "/" . [:pick $d 0 4] . " " . [:pick [/system clock get time] 0 5])
:local who ""
:local n 0
:foreach i in=[/ip firewall address-list find where list="nordvpn-clients" and disabled=no] do={
  :local c [/ip firewall address-list get $i comment]
  :local name $c
  :if ([:typeof [:find $c ": "]] = "num") do={ :set name [:pick $c ([:find $c ": "] + 2) [:len $c]] }
  :if ($name = "laptop") do={ :set name "port\\u00e1til" }
  :if ($n = 0) do={ :set who ("El " . $name) } else={ :set who ($who . " y el " . $name) }
  :set n ($n + 1)
}
:if ($n = 0) do={ :set who "Ning\\u00fan dispositivo" }
:local p [/interface wireguard peers find where interface="nordvpn"]
:local pc [/interface wireguard peers get $p comment]
:local city [:pick $pc ([:find $pc "("] + 1) [:find $pc ")"]]
:local srv [:pick [/interface wireguard peers get $p name] 5 99]
:local msg ""
:if ($state = "up") do={
  :local ok false
  :for i from=1 to=20 do={
    :if (!$ok) do={
      :local hs [/interface wireguard peers get $p last-handshake]
      :if ([:typeof $hs] = "time" and $hs < 3m) do={ :set ok true } else={ :delay 1s }
    }
  }
  :local verb "sale"
  :if ($n > 1) do={ :set verb "salen" }
  :if ($ok) do={
    :set msg ("\\ud83d\\udd12 NordVPN conectado\\nServidor: " . $city . " (" . $srv . ")\\n" . $who . " " . $verb . " ahora a internet por " . $city . ".\\n" . $stamp)
  } else={
    :set msg ("\\u26a0\\ufe0f NordVPN activado, pero el servidor " . $city . " (" . $srv . ") no responde.\\n" . $who . " no tiene internet hasta que se apague la VPN o se cambie de servidor.\\n" . $stamp)
  }
}
:if ($state = "down") do={
  :local verb "vuelve"
  :if ($n > 1) do={ :set verb "vuelven" }
  :set msg ("\\ud83d\\udd13 NordVPN desconectado\\n" . $who . " " . $verb . " a salir por Digi.\\n" . $stamp)
}
:if ([:len $msg] > 0) do={
  :local body ("{\"message\":\"" . $msg . "\",\"recipient\":\"" . $phone . "\"}")
  :onerror e in={
    /tool fetch url=$url http-method=post http-header-field="Content-Type: application/json,accept: application/json" http-data=$body output=none
    :log info ("nordvpn-notify: WhatsApp message sent (" . $state . ")")
  } do={ :log warning ("nordvpn-notify: WhatsApp message not sent: " . $e) }
}
}
```

Part by part:

| Part | In plain words |
|------|----------------|
| `:local phone`, `:local url` | Who gets the message and the bot's address (the same request as `curl -X POST .../api/v1/notifications` with `message` and `recipient`). |
| `:local stamp ...` | Turns the router's date `2026-12-05` and time into `05/12/2026 18:13`. |
| `:foreach ... nordvpn-clients ... disabled=no` | Goes through the devices that are **enabled** in the list and builds "El portátil y el Apple TV". The part after `NordVPN: ` in each comment is used as the name. |
| `:local city`, `:local srv` | Takes "Zurich" from the peer's comment and "ch476" from its name `nord-ch476`. |
| `$state` | The word `nordvpn-sync` passes in: `up` or `down`. |
| `:for i from=1 to=20 ... last-handshake ... < 3m` | **"Is the server really answering?"** WireGuard renews its contact with the server (the *handshake*) about every 2 minutes. If there was contact in the last 3 minutes, the tunnel works. Waits up to 20 seconds for it. |
| `:if ($ok)` | Server answered: "🔒 conectado". Otherwise: "⚠️ ... no responde", because the listed devices have no internet while the tunnel is on but dead. |
| `\\u00e1`, `\\ud83d\\udd12`, `\\n` | Accents, emojis and line breaks written as JSON codes (`á`, 🔒, new line), so they arrive correctly from the router. |
| `/tool fetch ... http-method=post ... http-data=$body` | Sends the message to the bot, like the `curl` command. |
| `:onerror ... :log warning` | If the bot does not answer, writes "WhatsApp message not sent" in the router log. Nothing else is affected. |

To send a test message by hand (it sends a real WhatsApp message):

```rsc
:execute script={ :local f [:parse [/system script get nordvpn-notify source]]; $f state="up" }
```

#### `scripts/backup_mikrotik_configs.py`: backup

Runs on the computer, not on the router. It reads the configuration of both routers, saves the full version in `config/raw/` (private, never in git) and a version without passwords, keys, MAC addresses and phone numbers in `config/sanitized/`.

### How the router chooses NordVPN (on) or Digi (off)

Three parts work together:

1. **The timer** (Step 8, *System → Scheduler*) runs the script every 3 seconds, like a guard checking the NordVPN door.
2. **The `nordvpn-sync` script** (*System → Scripts*) makes the decision:

   | NordVPN door | Sticker rules | What the script does |
   |--------------|---------------|----------------------|
   | Open | Off | Turns them **on**: new connections use NordVPN |
   | Open | On | Nothing, already right |
   | Closed | On | Turns them **off** and clears the tunnel's connections: traffic uses Digi |
   | Closed | Off | Nothing, already right |

   With no sticker, traffic follows the router's normal directions, which lead to Digi.
3. **The backup route** (Step 3, *IP → Routes*) covers the seconds before the script notices. The `via-nordvpn` directions have two exits: `nordvpn` (distance 1, the default), ignored when the door is closed, and `Digi` (distance 10), used only when the first is unavailable.

**Turning on:** enable `nordvpn` → within about 3 seconds the stickers are enabled → **new** connections use NordVPN. Those already open stay on Digi until they close.

**Turning off:** disable `nordvpn` → the backup route takes over → within about 3 seconds the stickers are disabled and the old connections cleared → apps reconnect through Digi.

"On" means the **interface is enabled**. The script does not check whether NordVPN's server answers: if the server fails, traffic does not move to Digi until the interface is disabled.

### What was done, in order

1. **Looked before changing:** read the router's rules and resolved the IPTV site. It is behind Cloudflare, with two shared addresses.
   ```bash
   dig +short A <IPTV_HOSTNAME>
   ```
   ```rsc
   /ip firewall filter print where chain=forward
   /ip firewall mangle print
   /ip route print
   ```
2. **First version:** steps 1 to 7 with server `es212` (Spain), plus a filter that sent only the IPTV site to the tunnel (removed in point 10). The setup file was copied with `scp`, loaded with `/import` and deleted afterwards.
3. **The site refused `es212`** (error 403) and the server was slow (about 3.5 Mbps). Other servers were tested with temporary rules that affected only test connections.
4. **Changed to `es260` (Madrid)**, which answered well and gave about 320 Mbps.
   ```rsc
   /interface wireguard peers set [find where interface=nordvpn] name=nord-es260 endpoint-address=79.127.139.114 public-key="8dFfTRFy+rdP/za5nuCfylCOwjTD0hN52cjn3s+i5Rw=" comment="NordVPN es260.nordvpn.com (Madrid)"
   ```
5. **Channels still failed right after switching on**, so all the laptop's traffic was sent through the VPN as a test, with a 30-minute automatic undo. Channels then played.
6. **Changed to `ch476` (Zurich)** because the exit had to be outside Spain.

   | Server | Exit | Site's answer | Speed (one run) |
   |--------|------|---------------|-----------------|
   | `ch476` Zurich (**in use**) | CH | Accepted | 233 Mbps |
   | `nl836` Amsterdam | NL | Accepted | 230 Mbps |
   | `uk2108` London | GB | Accepted | 209 Mbps |
   | `de1153` Frankfurt | DE | Accepted | 206 Mbps |
   | `uk2084` London | GB | Refused (403) | 241 Mbps |
   | `be289` Brussels | BE | Refused (403) | 229 Mbps |

7. **Connections stalled when switching off**, so the laptop rules became permanent and the Digi fallback route and `nordvpn-sync` were added. The interface was then switched off and on twice to test it.
8. **Channels failed for about 2.5 minutes after switching on.** The first version of the script deleted the open video connection, so the provider probably still counted it as active and refused a second one. The site's replies were observed with a temporary rule, then removed. Since then only **new** connections are marked and nothing is cut when switching on.
9. **Apple TV added** by replacing the laptop's fixed address with the `nordvpn-clients` list.
   ```rsc
   /ip firewall mangle set [find where comment="NordVPN: mark laptop connections"] !src-address src-address-list=nordvpn-clients
   ```
10. **IPTV site filter removed**, because the devices are now chosen by the list. These were the commands (the sync script was also updated):
    ```rsc
    /ip firewall mangle remove [find where comment="NordVPN: mark selected hosts"]
    /ip firewall filter remove [find where comment="NordVPN: bypass fasttrack (out)" or comment="NordVPN: bypass fasttrack (in)"]
    /ip firewall address-list remove [find where list="via-nordvpn" and !dynamic]
    ```

11. **Automatic mode (2026-12-02):** checked what hayahora.futbol publishes and found the per-provider text files. Saved a full copy of the configuration, then tested on the router, without switching anything, that it can download the Digi file over HTTPS and decide correctly:

    | Test | Result |
    |------|--------|
    | Digi list (blocking active at the time) | si |
    | Movistar list (empty at the time) | no |
    | An address that does not exist | error caught, no change |

    Then added the `nordvpn-auto` script and scheduler (copied with `scp`, loaded with `/import`, file deleted). The first run read Sí with the VPN already on and correctly did nothing. The scheduler was confirmed running on its own every 2 minutes.
12. **Fixed automatic switch-off (2026-12-03):** the VPN had stayed on all night after the blocking ended. Cause and fix are explained in [Why the first version never switched off](#why-the-first-version-never-switched-off). The script's text was replaced with `/system script set [find name="nordvpn-auto"] source={...}`; the timer was not changed. The router then switched NordVPN off by itself.
13. **Removed the firewall rule "Log dropped WAN forward traffic" (2026-12-03).** Despite its name it did not drop anything: it wrote one line in the router log for almost every new connection passing through the router, so the log (kept in memory, about 1000 lines) was overwritten within minutes and real messages were lost. That is why the bug in point 12 left no trace.
    ```rsc
    /ip firewall filter remove [find where comment="Log dropped WAN forward traffic"]
    ```
14. **WhatsApp notifications (2026-12-05):** checked that the router reaches the bot over HTTPS (a harmless `GET`, answered "405 Method Not Allowed", so nothing was sent), then added `nordvpn-notify` and the two `:execute` lines in `nordvpn-sync`. The first test sent a wrong "⚠️ no responde" message: the check expected contact with the server within 30 seconds, but a working tunnel only renews it about every 2 minutes. The limit was changed to 3 minutes and a second test sent the correct "🔒 conectado" message. The backup script now masks phone numbers.

All temporary test rules and timers were removed.

### Common changes

**Add or remove a device** (it needs a fixed IP):

```rsc
/ip firewall address-list add list=nordvpn-clients address=172.26.0.X comment="NordVPN: name"
/ip firewall address-list remove [find where list=nordvpn-clients and address=172.26.0.X]
```

**Change server.** Get a server's name, address and public key (country `209` is Switzerland, `153` the Netherlands):

```bash
curl -sg 'https://api.nordvpn.com/v1/servers/recommendations?filters[country_id]=209&filters[servers_technologies][identifier]=wireguard_udp&limit=3' | python3 -c '
import sys, json
for s in json.load(sys.stdin):
    key = [m["value"] for t in s["technologies"] if t["identifier"] == "wireguard_udp" for m in t["metadata"] if m["name"] == "public_key"][0]
    print(s["hostname"], s["station"], key)'
```

```rsc
/interface wireguard peers set [find where interface=nordvpn] name=nord-NAME endpoint-address=SERVER_IP public-key="SERVER_PUBLIC_KEY" comment="NordVPN NAME"
```

**Change the private key** (for example, after rotating it at NordVPN):

```rsc
/interface wireguard set [find where name=nordvpn] private-key="<NEW_PRIVATE_KEY>"
```

### If something does not work

| Problem | What to do |
|---------|------------|
| A channel does not start after switching | Wait 2–3 minutes and retry: the provider may still be counting the old stream. Next time, stop the video first. |
| No internet with the VPN on | The NordVPN server may be down. Run `nordvpn-off`, then change server. |
| A site or app refuses to play | It may block VPNs or be limited to Spain. Switch off, or try another server. |
| A device still uses Digi | Close and reopen its apps, and check that its IP is in `nordvpn-clients` and that the entry is not disabled. |
| The VPN switches by itself | Automatic mode is on. Disable the `nordvpn-auto` scheduler to control it by hand. |
| Automatic mode does nothing | Look for `nordvpn-auto:` warnings in the log. The router may not reach hayahora.futbol. |

Useful checks in the router terminal:

```rsc
/interface wireguard print
/interface wireguard peers print proplist=name,last-handshake,rx,tx where interface=nordvpn
/ip firewall mangle print stats where comment~"NordVPN"
/ip firewall connection print where reply-dst-address~"^10.5.0.2"
/log print where message~"nordvpn-sync"
/log print where message~"nordvpn-auto"
/system scheduler print where name~"nordvpn"
```

### Known limits

- **No kill switch:** with the VPN off, traffic uses Digi.
- **It follows the switch, not NordVPN's health:** if the server fails while the VPN is on, the listed devices lose internet until it is switched off.
- **IPv4 only**, and name lookups (DNS) still go through the home router.
- **Not yet verified:** the Apple TV's traffic through the tunnel (as of the 2026-12-02 backup its entry in `nordvpn-clients` is **disabled**, so it currently uses Digi), and switching on after the IPTV filter was removed. The VPN was off during both changes.
- **Automatic mode depends on hayahora.futbol:** if the site stops publishing or changes the file's address or format, the VPN stays as it is. Automatic switch-off was seen working on 2026-12-03 and automatic switch-on on 2026-12-05 (18:13).
- **Up to about 2 minutes of delay** before switching on, and about 3 before switching off.
- **WhatsApp messages:** the "conectado" message was tested by hand; the messages sent by real switches (on and off) had not been seen yet when this was written. If the bot is down, the message is lost (only a warning in the router log). Switching the VPN off and on within 3 minutes could report "conectado" from the previous contact with the server.

### Removing everything

Save a backup first. The timers must go before the scripts and rules they use:

```rsc
/system scheduler remove [find where name="nordvpn-auto" or name="nordvpn-sync"]
/system script remove [find where name~"^nordvpn-"]
/interface wireguard disable [find where name="nordvpn"]
/ip firewall mangle remove [find where comment~"^NordVPN"]
/ip firewall filter remove [find where comment~"^NordVPN"]
/ip firewall nat remove [find where comment="NordVPN"]
/ip firewall address-list remove [find where list="nordvpn-clients"]
/ip route remove [find where routing-table="via-nordvpn"]
/routing table remove [find where name="via-nordvpn"]
/ip address remove [find where interface="nordvpn"]
/interface wireguard peers remove [find where interface="nordvpn"]
/interface wireguard remove [find where name="nordvpn"]
```

These removal commands have not been run.

---

## Automated Router Backup & Sanitization

The script connects to:
- `isp`: `172.26.0.1`
- `backend`: `172.26.32.1`
- user: `admin`

Passwords are loaded from `.env`.

### 1) Configure `.env`

Create/update:

```env
ROUTER_ISP_PASSWORD=your_password_here
ROUTER_BACKEND_PASSWORD=your_password_here
```

Optional host overrides:

```env
ROUTER_ISP_HOST=172.26.0.1
ROUTER_BACKEND_HOST=172.26.32.1
```

### 2) Run backup

```bash
./scripts/backup_mikrotik_configs.py
```

Output:
- raw: `config/raw/<router>-<timestamp>.rsc`
- sanitized: `config/sanitized/<router>-<timestamp>.sanitized.rsc`

## Security Rules

- Never commit `config/raw/`.
- Never commit real credentials.
- Review sanitized files before commit.
- If a secret is ever exposed, rotate it immediately.

## Troubleshooting Guide

### DHCP Not Working with Multiple Bonding Cables

#### Symptom
When bonding multiple cables between a MikroTik router and a managed switch:
- ✅ Static IPs work fine
- ✅ Ping works fine
- ❌ DHCP Discover fails (no lease obtained)
- ✅ Single cable works perfectly

#### Root Cause
This issue typically occurs when there is a **mismatch between link aggregation modes** on the two devices:

| Device       | Configuration                    | Negotiation                              |
|--------------|----------------------------------|------------------------------------------|
| **MikroTik** | `mode=802.3ad` (LACP)            | Expects dynamic negotiation with partner |
| **Switch** LG-SWG24-WEB  | Static Port Trunk / Port Bonding | **No LACP handshake**                    |

Many inexpensive switches (e.g., Realtek-based) have **two separate features**:
1. **Static Trunk / Port Trunk** – Groups ports without protocol negotiation
2. **LACP / 802.3ad** – Dynamic link aggregation (separate menu/page on most switches)

When the switch uses static trunking while MikroTik expects LACP, broadcasts (like DHCP Discover) are often the first to fail because the trunk isn't agreed upon properly between both ends.

#### Solution

**Step 1:** Verify your switch configuration.
Check if your switch has a separate **LACP**, **Link Aggregation**, or **802.3ad** menu page.
- **If it does:** Enable LACP on the switch trunk and keep MikroTik's `mode=802.3ad`.
- **If it doesn't:** Proceed to Step 2.

**Step 2:** Change MikroTik bonding mode from LACP to static aggregation.

Update your bonding interface to use `balance-xor` mode (designed for static trunks):

```
/interface bonding
set LAG-SWITCH-V2 mode=balance-xor transmit-hash-policy=layer-2-and-3
```

Or in separate commands:
```
/interface bonding
set LAG-SWITCH-V2 mode=balance-xor
set LAG-SWITCH-V2 transmit-hash-policy=layer-2-and-3
```

**Explanation of parameters:**
- `mode=balance-xor` – Distributes traffic using XOR of MAC addresses; works with static trunks
- `transmit-hash-policy=layer-2-and-3` – Better distribution than `layer-2` alone; uses MAC + IP to select outgoing port

**Step 3 (Optional):** Verify bonding status.
Run:
```
/interface bonding monitor LAG-SWITCH-V2 once
```

- **With LACP:** You'll see `actor-key`, `partner-key`, and detailed state information
- **Without LACP:** You'll only see `active-port` and `inactive-port` — confirming static mode

#### Why DHCP Fails First

DHCP is **broadcast traffic**:
```
Source: 0.0.0.0
Destination: 255.255.255.255
Flags: BROADCAST
```

When a trunk isn't properly negotiated:
- **Unicast traffic** (ping, SSH) may work because it flows through one cable at a time
- **Broadcast traffic** (DHCP Discover, ARP broadcasts) fails because:
  - The trunk may not properly flood frames across all bundled ports
  - Frames may be duplicated or dropped inconsistently
  - The switch and MikroTik disagree on trunk membership

Removing the bond and using a single cable bypasses the trunk entirely, which is why single-cable configurations work.

---

## Professionalization Roadmap (Practical)

1. Keep **single NAT boundary** at ISP edge router.
2. Use **clear VLAN segmentation** (management, servers, users, optional guest/iot).
3. Enforce **least-privilege firewall rules** between VLANs.
4. Centralize and version-control **sanitized config snapshots**.
5. Add monitoring/observability (latency, packet loss, service reachability).
6. Document each change with before/after notes.

## Notes

This repo is meant to evolve with the network. Keep changes incremental, tested, and easy to roll back.

## Session Resume Checklist

Use this checklist at the beginning of the next session:

1. Pull latest backups:
   ```bash
   ./scripts/backup_mikrotik_configs.py
   ```
2. Read, in order:
   - this `README.md`
   - latest `config/sanitized/isp-*.sanitized.rsc`
   - latest `config/sanitized/backend-*.sanitized.rsc`
3. Confirm current state:
   - ISP direct publish to `172.26.20.37` (`443`, `4000` → to-ports `443`)
   - backend `srcnat masquerade` on `UPLINK-A` still **enabled** (pending removal)
   - backend legacy `dstnat` disabled
   - ISP static routes to `172.26.10/20/30/32/50` via `172.26.40.2`
   - backend LAG `LAG-SWITCH-V2` trunk tagged 10/20/30
   - WireGuard `wg0` running on backend, peers `laptop` + `spare`, UDP `51820` forwarded from ISP
   - MetalLB BGP peers configured on backend (local AS 64512, peers to `172.26.20.248`, `.247`, `.246`)
  4. Continue from `Pending` checklist under **Current Migration Status**.

Starter prompt for next time:

```text
Continue Network project.
Read README.md and latest config/sanitized/*.sanitized.rsc first.
Then continue from the Pending checklist.
```

## Live Topology Snapshot (Latest Router Exports)

Source: `config/sanitized/*-20261205-201631.sanitized.rsc`

```mermaid
flowchart TB
    subgraph WAN["WAN edge"]
        I[Internet]
        ONT[ONT / ISP fiber]
        I --- ONT
    end

    subgraph RoomA["Room A — ISP Router RB4011 (Internet Router)"]
        DIGI["PPPoE Digi\nvia VLAN_DIGI id 20 on WAN ether1\nadd-default-route"]
        A["ISP Router\nidentity: Internet Router"]
        ETHB["ETH-BRIDGE\n172.26.0.1/24\nDHCP + DNS"]
        A4["ether4\n172.26.40.1/30\nLink to Router B"]
        ONT --> DIGI --> A
        A --- ETHB
        A --- A4
        LAN0["Room A LAN clients\n172.26.0.0/24\neth2,3,5–10 on bridge"]
        ETHB --- LAN0
        PI["pi.martinez-saweczko.es\n172.26.0.25"]
        ETHB --- PI
    end

    subgraph Transit["Transit link /30"]
        T["172.26.40.0/30\nA: 172.26.40.1 ↔ B: 172.26.40.2"]
    end

    subgraph RoomB["Room B — Backend Router RB4011 (MikroRouter)"]
        B["Backend Router\nidentity: MikroRouter"]
        UA["UPLINK-A ether1\n172.26.40.2/30\ndefault GW 172.26.40.1"]
        BL["BRIDGE-LAN\nvlan-filtering=yes\n172.26.32.1/24 legacy"]
        V10["VLAN10-MGMT\n172.26.10.1/24\nDHCP 10.100–10.254"]
        V20["VLAN20-SERVERS\n172.26.20.1/24\nDHCP 20.100–20.254"]
        V30["VLAN30-USERS\n172.26.30.1/24\nDHCP 30.100–30.254"]
        LAG["LAG-SWITCH-V2\nbalance-xor\nslaves ether7–10\ntagged trunk 10,20,30"]
        E2["ether2/3 access\nPVID 10 untagged"]
        E5["ether5 access\nPVID 20 untagged"]
        B --- UA
        B --- BL
        BL --- V10
        BL --- V20
        BL --- V30
        BL --- LAG
        BL --- E2
        BL --- E5
    end

    subgraph Switch["Managed switch"]
        SW["Switch L2\nMGMT 172.26.10.250"]
        SW10["VLAN 10 access ports"]
        SW20["VLAN 20 access ports"]
        SW30["VLAN 30 access ports"]
        SW --- SW10
        SW --- SW20
        SW --- SW30
    end

    subgraph Hosts["Key hosts"]
        WEB["Envoy Public Gateway\n172.26.20.37\nWAN publish target"]
        SRV["Server\n172.26.20.249 (DNS record)\nDNS: server, registry,\nperiodico, impresora"]
        LEG["Legacy / PXE path\n172.26.32.250 next-server\nleases e.g. .240"]
    end

    A4 --> T --> UA
    LAG --> SW
    SW20 --> WEB
    SW20 --> SRV
    BL -.-> LEG

    DIGI -->|"dst-nat WAN TCP 443,4000\n→ 172.26.20.37:443"| WEB
    A -->|"static routes via 172.26.40.2"| V10
    A -->|"static routes via 172.26.40.2"| V20
    A -->|"static routes via 172.26.40.2"| V30
    A -->|"static route via 172.26.40.2"| BL

    classDef edge fill:#1f2937,color:#fff,stroke:#60a5fa,stroke-width:2px;
    classDef router fill:#0b3d2e,color:#fff,stroke:#34d399,stroke-width:2px;
    classDef net fill:#172554,color:#fff,stroke:#60a5fa,stroke-width:1.5px;
    classDef host fill:#3f1d2e,color:#fff,stroke:#f472b6,stroke-width:1.5px;
    classDef switch fill:#3a2e0b,color:#fff,stroke:#fbbf24,stroke-width:1.5px;
    classDef lag fill:#422006,color:#fff,stroke:#fb923c,stroke-width:1.5px;

    class I,ONT,DIGI edge;
    class A,B,ETHB,A4,UA,BL router;
    class V10,V20,V30,LAN0,T net;
    class WEB,SRV,LEG,PI host;
    class SW,SW10,SW20,SW30 switch;
    class LAG,E2,E5 lag;
```

### Addressing & L3 summary

| Segment | CIDR | Gateway / device | Notes |
|--------|------|------------------|--------|
| Room A LAN | `172.26.0.0/24` | ISP `172.26.0.1` on `ETH-BRIDGE` | DHCP + DNS on ISP |
| Transit A↔B | `172.26.40.0/30` | A `ether4` / B `UPLINK-A` | Point-to-point |
| Legacy LAN | `172.26.32.0/24` | Backend `172.26.32.1` on `BRIDGE-LAN` | DHCP + PXE next-server `172.26.32.250` |
| VLAN10 MGMT | `172.26.10.0/24` | Backend `172.26.10.1` on `VLAN10-MGMT` | Switch MGMT at `.250` |
| VLAN20 SERVERS | `172.26.20.0/24` | Backend `172.26.20.1` on `VLAN20-SERVERS` | Envoy Public Gateway `.37`, server `.249` |
| VLAN30 USERS | `172.26.30.0/24` | Backend `172.26.30.1` on `VLAN30-USERS` | — |

### Key operational notes (from latest exports)

- **NAT boundary**: ISP does single `srcnat masquerade` on `Digi` (PPPoE). Backend still has `srcnat masquerade out-interface=UPLINK-A` enabled → **double NAT today** (tracked in Pending).
- **WAN publish**: ISP `dst-nat` on `Digi` forwards `TCP 443,4000` → `172.26.20.37:443` (Envoy Public Gateway). Legacy `dst-nat` to `172.26.40.2` and `172.26.32.250` are **disabled**.
- **Backend LAG**: `LAG-SWITCH-V2` (`balance-xor`, default transmit hash) on `ether7–10`; trunk carries VLANs 10,20,30 tagged.
- **Bridge VLAN filtering**: `BRIDGE-LAN` has `vlan-filtering=yes`; tagged members include `BRIDGE-LAN` (CPU) and `LAG-SWITCH-V2`; access ports `ether2/3` PVID 10, `ether5` PVID 20.
- **ISP static routes**: Five routes to `172.26.10/20/30/32/50.0/24` via `172.26.40.2`.
- **Backend firewall**: Accept rules for ISP (`172.26.0.0/16`) → VLAN20/VLAN30 via `UPLINK-A`; inter-VLAN allows between legacy/VLAN10/VLAN20; default-drop rules are **disabled** (tracked in Pending).
- **DHCP pools**: ISP pool aligned to `/24` (`172.26.0.2–172.26.0.254`); backend VLAN pools scoped to `/24` each.

## Network Topology (D2)

A professional, container-based topology snapshot built with [D2](https://d2lang.com).
Source and rendering instructions live in [`docs/topology/`](docs/topology/README.md).

![Network Topology](docs/topology/topology.svg)

### Legend

| Color (stroke) | Element type |
|----------------|--------------|
| Blue (`#60a5fa`) | WAN edge, Room A LAN, Transit /30 |
| Green (`#34d399`) | Routers (ISP, Backend) |
| Amber (`#fbbf24`) | Managed switch |
| Violet (`#a78bfa`) | VLAN20 SERVERS |
| Green (`#34d399`) | VLAN10 MGMT |
| Lime (`#a3e635`) | VLAN30 USERS |
| Red (`#f87171`) | Legacy LAN (deprecated) |
| Pink (`#f472b6`) | Physical hosts / WAN publish target |
| Orange (`#fb923c`, thick) | LAG-SWITCH-V2 trunk |

Edge styles:
- **Solid arrows** = physical / L2-L3 links.
- **Dashed violet** = dual-homed host (same physical machine: VLAN20 service NIC + VLAN10 KVM-mgmt NIC).
- **Dashed pink** = WAN dst-nat publish (`443,4000`). The diagram still shows the old target `172.26.20.249`; the live target is `172.26.20.37`.
- **Dashed green** = ISP static routes to rack networks via `172.26.40.2`.

### Notes

- **Dual-homed hosts**: `server` / `k8s1` / `k8s2` / `k8s3` each have a VLAN20
  (services) and a VLAN10 (KVM management) interface on the same physical machine.
- **WAN publish**: ISP `dst-nat` forwards WAN TCP `443,4000` → `172.26.20.37:443`
  (Envoy Public Gateway on VLAN20). Legacy `dst-nat` to `172.26.32.250` is disabled.
- **LAG**: `LAG-SWITCH-V2` (`balance-xor`, default transmit hash) on `ether7-10`
  connects backend router to switch, carrying VLANs 10/20/30 tagged.
- **Static routes**: ISP holds five routes to `172.26.10/20/30/32/50.0/24` via `172.26.40.2`.
- **Legacy LAN** (`172.26.32.0/24`): still active on `BRIDGE-LAN`; migration to
  VLANs is tracked in the Pending checklist.

To regenerate the SVG after editing: see [`docs/topology/README.md`](docs/topology/README.md).

## Diagram Formats

This project uses two diagram formats:

### Mermaid (in-document snapshots)

- Used for inline live-topology snapshots elsewhere in this `README.md`.
- Renders natively on GitHub; text-based for clean diffs.
- Update whenever topology, VLANs, or routing changes.

### D2 (professional topology)

- Used for the dedicated network topology above (`docs/topology/`).
- Container-based layout, color-coded VLANs, richer styling.
- Requires committing the rendered SVG alongside the `.d2` source.
- See [`docs/topology/README.md`](docs/topology/README.md) for install/render steps.
