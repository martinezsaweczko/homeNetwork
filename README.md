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

Source: `config/sanitized/*-20261201-210433.sanitized.rsc`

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

Source: `config/sanitized/*-20261201-210433.sanitized.rsc`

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
