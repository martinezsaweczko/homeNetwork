# 2026-12-02 19:50:39 by RouterOS 7.23.2
# software id = 7V74-E806
#
# model = RB4011iGS+
# serial number = __REDACTED__
/interface bridge
add name=ETH-BRIDGE
/interface ethernet
set [ find default-name=ether1 ] name=WAN
/interface wireguard
add comment=NordVPN listen-port=28757 mtu=1420 name=nordvpn private-key=__REDACTED__
/interface vlan
add interface=WAN name=VLAN_DIGI vlan-id=20
/interface pppoe-client
add add-default-route=yes comment="Interface ONT" disabled=no interface=\
    VLAN_DIGI name=Digi password=__REDACTED__ user=__REDACTED__
/interface wireless security-profiles
set [ find default=yes ] supplicant-identity=MikroTik
/ip pool
add name=dhcp_pool0 ranges=172.26.0.2-172.26.0.254
/ip dhcp-server
add address-pool=dhcp_pool0 interface=ETH-BRIDGE name=dhcp1
/routing table
add comment=NordVPN fib name=via-nordvpn
/system script
add dont-require-permissions=no name=nordvpn-on owner=admin policy=\
    read,write,test source=\
    "/interface wireguard enable [find where name=\"nordvpn\"]"
add dont-require-permissions=no name=nordvpn-off owner=admin policy=\
    read,write,test source=\
    "/interface wireguard disable [find where name=\"nordvpn\"]"
add dont-require-permissions=no name=nordvpn-sync owner=admin policy=\
    read,write,test source="\r\
    \n:local up [/interface get [find where name=\"nordvpn\"] running]\r\
    \n:local off [/ip firewall mangle get [find where comment=\"NordVPN: mark \
    laptop connections\"] disabled]\r\
    \n:if (\$up and \$off) do={\r\
    \n  /ip firewall mangle enable [find where comment=\"NordVPN: mark laptop \
    connections\" or comment=\"NordVPN: route marked connections\"]\r\
    \n  :log info \"nordvpn-sync: tunnel up, new connections via NordVPN\"\r\
    \n}\r\
    \n:if ((!\$up) and (!\$off)) do={\r\
    \n  /ip firewall mangle disable [find where comment=\"NordVPN: mark laptop\
    \_connections\" or comment=\"NordVPN: route marked connections\"]\r\
    \n  :foreach c in=[/ip firewall connection find where reply-dst-address~\"\
    ^10.5.0.2\" or connection-mark=\"nordall\"] do={ :do { /ip firewall connec\
    tion remove \$c } on-error={} }\r\
    \n  :log info \"nordvpn-sync: tunnel down, laptop via Digi\"\r\
    \n}\r\
    \n"
add comment="NordVPN: follow hayahora.futbol (Digi list)" \
    dont-require-permissions=no name=nordvpn-auto owner=admin policy=\
    read,write,test source="\r\
    \n# Turns NordVPN on when hayahora.futbol says Digi is blocking (Si),\r\
    \n# and off after two \"No\" answers in a row. Disable the scheduler\r\
    \n# \"nordvpn-auto\" to control the VPN by hand.\r\
    \n:global nordAutoNoCount\r\
    \n:if ([:typeof \$nordAutoNoCount] != \"num\") do={ :set nordAutoNoCount 0\
    \_}\r\
    \n:local answer \"\"\r\
    \n:do {\r\
    \n  :local r [/tool fetch url=\"https://hayahora.futbol/estado/blocked-dig\
    i.txt\" output=user as-value]\r\
    \n  :if ((\$r->\"status\") = \"finished\") do={\r\
    \n    :if ([:typeof [:find (\$r->\"data\") \".\"]] = \"num\") do={ :set an\
    swer \"si\" } else={ :set answer \"no\" }\r\
    \n  }\r\
    \n} on-error={ :log warning \"nordvpn-auto: hayahora.futbol not reachable,\
    \_no change\" }\r\
    \n:local vpnOn (![/interface get [find where name=\"nordvpn\"] disabled])\
    \r\
    \n:if (\$answer = \"si\") do={\r\
    \n  :set nordAutoNoCount 0\r\
    \n  :if (!\$vpnOn) do={\r\
    \n    /system script run nordvpn-on\r\
    \n    :log info \"nordvpn-auto: hayahora says SI (Digi blocking) -> NordVP\
    N ON\"\r\
    \n  }\r\
    \n}\r\
    \n:if (\$answer = \"no\") do={\r\
    \n  :set nordAutoNoCount (\$nordAutoNoCount + 1)\r\
    \n  :if (\$vpnOn and \$nordAutoNoCount >= 2) do={\r\
    \n    /system script run nordvpn-off\r\
    \n    :log info \"nordvpn-auto: hayahora says NO twice -> NordVPN OFF\"\r\
    \n  }\r\
    \n}\r\
    \n"
/interface bridge port
add bridge=ETH-BRIDGE interface=ether2
add bridge=ETH-BRIDGE interface=ether3
add bridge=ETH-BRIDGE interface=ether5
add bridge=ETH-BRIDGE interface=ether6
add bridge=ETH-BRIDGE interface=ether7
add bridge=ETH-BRIDGE interface=ether8
add bridge=ETH-BRIDGE interface=ether9
add bridge=ETH-BRIDGE interface=ether10
/interface wireguard peers
add allowed-address=0.0.0.0/0 comment="NordVPN ch476.nordvpn.com (Zurich)" \
    endpoint-address=86.104.249.177 endpoint-port=51820 interface=nordvpn \
    name=nord-ch476 persistent-keepalive=25s public-key=__REDACTED__
/ip address
add address=172.26.0.1/24 interface=ETH-BRIDGE network=172.26.0.0
add address=172.26.40.1/30 comment="Link to Router B" interface=ether4 \
    network=172.26.40.0
add address=10.5.0.2 comment=NordVPN interface=nordvpn network=10.5.0.2
/ip dhcp-server lease
add address=172.26.0.150 client-id=__REDACTED__ mac-address=__REDACTED__ server=dhcp1
add address=172.26.0.25 client-id=__REDACTED__ mac-address=__REDACTED__ server=dhcp1
add address=172.26.0.130 mac-address=__REDACTED__
add address=172.26.0.31 client-id=__REDACTED__ comment=tiraled \
    mac-address=__REDACTED__ server=dhcp1
add address=172.26.0.35 client-id=__REDACTED__ comment="Apple TV" \
    mac-address=__REDACTED__ server=dhcp1
add address=172.26.0.23 client-id=__REDACTED__ mac-address=__REDACTED__ server=dhcp1
add address=172.26.0.106 client-id=__REDACTED__ mac-address=__REDACTED__ server=dhcp1
/ip dhcp-server network
add address=172.26.0.0/24 boot-file-name=netboot.xyz.lkrn dns-server=\
    172.26.0.1 gateway=172.26.0.1 next-server=172.26.32.250
/ip dns
set allow-remote-requests=yes servers=172.26.20.38,8.8.8.8
/ip dns static
add cname=server.martinez-saweczko.es name=registry.martinez-saweczko.es \
    type=CNAME
add cname=server.martinez-saweczko.es name=periodico.martinez-saweczko.es \
    type=CNAME
add address=172.26.0.25 comment=pi name=pi.martinez-saweczko.es type=A
add cname=server.martinez-saweczko.es comment="DNS for Print" name=\
    impresora.martinez-saweczko.es type=CNAME
add address=172.26.20.249 name=server.martinez-saweczko.es type=A
add address=172.26.10.249 name=serverkvm.martinez-saweczko.es type=A
add address=172.26.10.248 comment=k8s1kvm.martinez-saweczko.es name=\
    k8s1kvm.martinez-saweczko.es type=A
add address=172.26.20.248 comment=k8s1.martinez-saweczko.es name=\
    k8s1.martinez-saweczko.es type=A
add address=172.26.20.247 comment=k8s2.martinez-saweczko.es name=\
    k8s2.martinez-saweczko.es type=A
add address=172.26.10.247 comment=k8s2kvm.martinez-saweczko.es name=\
    k8s2kvm.martinez-saweczko.es type=A
add address=172.26.20.246 comment=k8s3.martinez-saweczko.es name=\
    k8s3.martinez-saweczko.es type=A
add address=172.26.10.246 comment=k8s3kvm.martinez-saweczko.es name=\
    k8s3kvm.martinez-saweczko.es type=A
add address=172.26.20.34 comment=Grafana name=grafana.martinez-saweczko.es \
    type=A
add address=172.26.20.35 comment=MySQL name=mysql.martinez-saweczko.es type=A
add address=172.26.20.36 comment=Netflow name=netflow.martinez-saweczko.es \
    type=A
add address=172.26.20.34 comment=PiHole name=pihole.martinez-saweczko.es \
    type=A
add address=172.26.20.34 comment=whatsappbot name=\
    whatsappbot.martinez-saweczko.es type=A
add address=172.26.20.37 comment=kiosk.martinez-saweczko.es name=\
    kiosk.martinez-saweczko.es type=A
add address=172.26.20.34 comment=pdf.martinez-saweczko.es name=\
    pdf.martinez-saweczko.es type=A
add address=172.26.20.34 comment=claudeai.martinez-saweczko.es name=\
    claudeai.martinez-saweczko.es type=A
add address=172.26.20.34 comment=finanzas.martinez-saweczko.es name=\
    finanzas.martinez-saweczko.es type=A
add address=172.26.20.37 comment=mentorium name=\
    mentorium.martinez-saweczko.es type=A
add address=172.26.0.106 comment=epaper.martinez-saweczko.es name=\
    epaper.martinez-saweczko.es type=A
add address=172.26.20.37 comment=kiosko.martinez-saweczko.es name=\
    kiosko.martinez-saweczko.es type=A
add address=172.26.0.31 comment=tiraled.martinez-saweczko.es name=\
    tiraled.martinez-saweczko.es type=A
/ip firewall address-list
add address=172.26.0.23 comment="NordVPN: laptop" list=nordvpn-clients
add address=172.26.0.35 comment="NordVPN: Apple TV" disabled=yes list=\
    nordvpn-clients
/ip firewall filter
add action=accept chain=input comment="01. Allow Established/Related" \
    connection-state=established,related
add action=drop chain=input comment="02. Drop Invalid Connections" \
    connection-state=invalid
add action=add-src-to-address-list address-list=API_blacklist \
    address-list-timeout=1w chain=input connection-state=new dst-port=8728 \
    protocol=tcp src-address-list=API_temp_list
add action=add-src-to-address-list address-list=API_temp_list \
    address-list-timeout=1m chain=input connection-state=new dst-port=8728 \
    limit=5,5:packet protocol=tcp
add action=drop chain=input comment="Drop API Brute Force Attempts" \
    src-address-list=API_blacklist
add action=accept chain=input comment="03. Allow LAN Access to Router" \
    in-interface=ETH-BRIDGE
add action=drop chain=forward comment="NordVPN: drop new from tunnel to LAN" \
    connection-state=new in-interface=nordvpn
add action=accept chain=forward comment="NordVPN: bypass fasttrack (marked)" \
    connection-mark=nordall connection-state=established,related
add action=fasttrack-connection chain=forward comment=\
    "FastTrack Established/Related" connection-state=established,related
add action=accept chain=forward comment="Allow LAN to VLAN10" dst-address=\
    172.26.10.0/24 src-address=172.26.0.0/19
add action=accept chain=forward comment="Allow LAN to VLAN20" dst-address=\
    172.26.20.0/24 src-address=172.26.0.0/19
add action=accept chain=forward comment="Allow LAN to VLAN30" dst-address=\
    172.26.30.0/24 src-address=172.26.0.0/19
add action=accept chain=forward comment=\
    "Allow WAN published services to rack server *Envoy Public Gateway\"" \
    connection-state=new dst-address=172.26.20.37 dst-port=443,4000,80 \
    in-interface=Digi protocol=tcp
add action=drop chain=forward comment="06. Drop Invalid Connections" \
    connection-state=invalid
add action=accept chain=forward comment="Allow WireGuard to Backend" \
    connection-state=new dst-address=172.26.40.2 dst-port=51820 in-interface=\
    Digi protocol=udp
add action=drop chain=forward comment=\
    "07. Drop all other traffic to LAN from WAN" connection-state=new \
    in-interface=Digi
add action=accept chain=forward comment="Allow Dst-NAT'd traffic to Router B" \
    connection-state=new disabled=yes dst-address=172.26.40.2 dst-port=4000 \
    in-interface=Digi protocol=tcp
add action=accept chain=forward comment="Allow Dst-NAT: HTTPS to Router B" \
    connection-state=new disabled=yes dst-address=172.26.40.2 dst-port=443 \
    in-interface=Digi protocol=tcp
add action=accept chain=forward connection-state=new disabled=yes \
    dst-address=172.26.40.2 dst-port=80 in-interface=Digi protocol=tcp
add action=drop chain=input comment=\
    "04. Drop all other traffic to router from WAN" connection-state=new \
    in-interface=Digi
add action=log chain=forward comment="Log dropped WAN forward traffic" \
    log-prefix="WAN_FWD_DROP: "
add action=drop chain=input comment="NordVPN: drop new from tunnel to router" \
    connection-state=new in-interface=nordvpn
/ip firewall mangle
add action=change-mss chain=forward comment="NordVPN: MSS clamp" new-mss=\
    clamp-to-pmtu out-interface=nordvpn protocol=tcp tcp-flags=syn
add action=mark-connection chain=prerouting comment=\
    "NordVPN: mark laptop connections" connection-state=new dst-address=\
    !172.26.0.0/16 new-connection-mark=nordall src-address-list=\
    nordvpn-clients
add action=mark-routing chain=prerouting comment=\
    "NordVPN: route marked connections" connection-mark=nordall dst-address=\
    !172.26.0.0/16 new-routing-mark=via-nordvpn passthrough=no src-address=\
    172.26.0.0/16
/ip firewall nat
add action=masquerade chain=srcnat out-interface=Digi
add action=dst-nat chain=dstnat comment="Forward HTTPS to Router B Uplink" \
    disabled=yes dst-port=443 in-interface=Digi protocol=tcp to-addresses=\
    172.26.40.2 to-ports=443
add action=dst-nat chain=dstnat disabled=yes dst-port=80 in-interface=Digi \
    protocol=tcp to-addresses=172.26.40.2 to-ports=80
add action=dst-nat chain=dstnat comment=\
    "Router A: Forward 4000 to Router B Uplink" disabled=yes dst-port=4000 \
    in-interface=Digi protocol=tcp to-addresses=172.26.40.2 to-ports=4000
add action=dst-nat chain=dstnat comment="WAN 443 -> 172.26.32.250" disabled=\
    yes dst-port=443,80 in-interface=Digi protocol=tcp to-addresses=\
    172.26.32.250 to-ports=443
add action=dst-nat chain=dstnat comment="WAN 4000 -> 172.26.32.250" disabled=\
    yes dst-port=4000 in-interface=Digi protocol=tcp to-addresses=\
    172.26.32.250 to-ports=4000
add action=dst-nat chain=dstnat comment=\
    "WAN 443 -> 172.26.20.37 (VLAN20 Envoy Public Gateway)" dst-port=443,4000 \
    in-interface=Digi protocol=tcp to-addresses=172.26.20.37 to-ports=443
add action=dst-nat chain=dstnat comment="WireGuard to Backend" dst-port=51820 \
    in-interface=Digi protocol=udp to-addresses=172.26.40.2 to-ports=51820
add action=masquerade chain=srcnat comment=NordVPN out-interface=nordvpn
/ip route
add dst-address=172.26.32.0/24 gateway=172.26.40.2
add comment="Habitacion David MGMT" disabled=no distance=1 dst-address=\
    172.26.10.0/24 gateway=172.26.40.2 routing-table=main
add comment="Habitacion David  SERVERS" disabled=no distance=1 dst-address=\
    172.26.20.0/24 gateway=172.26.40.2 routing-table=main
add comment="Habitacion David  USERS" disabled=no distance=1 dst-address=\
    172.26.30.0/24 gateway=172.26.40.2 routing-table=main
add comment="WireGuard VPN subnet" dst-address=172.26.50.0/24 gateway=\
    172.26.40.2
add comment=NordVPN dst-address=0.0.0.0/0 gateway=nordvpn routing-table=\
    via-nordvpn
add comment="NordVPN: fallback to Digi" distance=10 dst-address=0.0.0.0/0 \
    gateway=Digi routing-table=via-nordvpn
/ip service
set ftp disabled=yes
set ssh address=172.26.0.0/16
set telnet disabled=yes
set www address=172.26.0.0/16 port=83
set winbox address=172.26.0.0/16
set api disabled=yes
/ip traffic-flow
set active-flow-timeout=1m enabled=yes
/ip traffic-flow target
add dst-address=172.26.20.36 version=ipfix
/snmp
set enabled=yes
/system clock
set time-zone-name=Europe/Madrid
/system identity
set name="Internet Router"
/system ntp client
set enabled=yes
/system ntp client servers
add address=es.pool.ntp.org
/system scheduler
add disabled=yes interval=1d name=nightly_reboot on-event="/system reboot" \
    policy=reboot,read,write,policy start-date=2026-05-10 start-time=03:00:00
add comment="NordVPN: follow interface state" interval=3s name=nordvpn-sync \
    on-event="/system script run nordvpn-sync" policy=read,write,test \
    start-date=2026-12-01 start-time=21:57:11
add comment="NordVPN: check hayahora.futbol every 2 minutes" interval=2m \
    name=nordvpn-auto on-event="/system script run nordvpn-auto" policy=\
    read,write,test start-time=startup
/tool sniffer
set file-limit=50000KiB file-name=dns-appletv filter-ip-address=\
    172.26.0.35/32
