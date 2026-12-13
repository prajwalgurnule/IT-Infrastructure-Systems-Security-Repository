# OpenVPN Remote Access Lab

An outside client reaches a private machine through an OpenVPN server.

- **Part 1:** Setup
- **Part 2:** How to use it
- **Part 3:** Troubleshooting

---

## Network design

```
                  bridged network 192.168.74.0/24                 host-only 192.168.170.0/24

 ┌────────────┐                        ┌────────────────────┐                  ┌────────────────┐
 │ vpnclient  │ ═══ VPN tunnel ══════► │   openvpnserver    │ ───────────────► │ internalserver │
 │ bridged IP │     10.8.0.0/24        │ 192.168.74.83      │                  │ 192.168.170.10 │
 │ 10.8.0.2   │     UDP 1194           │ 192.168.170.5      │                  │ gw .170.5      │
 └────────────┘                        │ 10.8.0.1 (tun0)    │                  └────────────────┘
                                       └────────────────────┘
```

| Machine | Adapter | IP address | Gateway |
|---|---|---|---|
| `openvpnserver` | Bridged (`ens160`) | `192.168.74.83` | `192.168.74.254` |
| `openvpnserver` | Host-only (`ens224`) | `192.168.170.5` | none |
| `vpnclient` | Bridged | from the network | `192.168.74.254` |
| `internalserver` | Host-only (`ens160`) | `192.168.170.10` | `192.168.170.5` |

Run all setup commands as root (`sudo -i`). Check card names with `ip -br a` before you start.

---

# Part 1 – Setup

## 1.1 Internal server

```bash
hostnamectl set-hostname internalserver

CON=$(nmcli -g GENERAL.CONNECTION device show ens160)
nmcli con mod "$CON" ipv4.method manual ipv4.addresses 192.168.170.10/24 \
  ipv4.gateway 192.168.170.5 ipv4.dns 8.8.8.8
nmcli con up "$CON"

systemctl enable --now sshd
```

No VPN software is needed on this machine.

## 1.2 VPN server: network and packages

```bash
hostnamectl set-hostname openvpnserver

CON=$(nmcli -g GENERAL.CONNECTION device show ens224)
nmcli con mod "$CON" ipv4.method manual ipv4.addresses 192.168.170.5/24 ipv4.never-default yes
nmcli con up "$CON"

setenforce 0
sed -i 's/^SELINUX=enforcing/SELINUX=permissive/' /etc/selinux/config

echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-openvpn.conf
sysctl -p /etc/sysctl.d/99-openvpn.conf

dnf install -y epel-release
dnf install -y openvpn easy-rsa openssl firewalld
```

## 1.3 VPN server: certificates

```bash
mkdir -p /etc/openvpn/easy-rsa
cp -r /usr/share/easy-rsa/3/. /etc/openvpn/easy-rsa/
cd /etc/openvpn/easy-rsa
chmod 700 .
```

Run these **one line at a time**, because some of them ask questions.

```bash
./easyrsa init-pki
./easyrsa build-ca nopass                 # Common Name: demo-ca
./easyrsa gen-req openvpnserver nopass    # press Enter
./easyrsa sign-req server openvpnserver   # type yes
./easyrsa gen-req client1 nopass          # press Enter
./easyrsa sign-req client client1         # type yes
./easyrsa gen-dh
```

```bash
cp pki/ca.crt pki/dh.pem pki/issued/openvpnserver.crt pki/private/openvpnserver.key /etc/openvpn/server/
```

> `nopass` on the CA is for lab use. In a real setup, leave it out and protect the CA with a password.

## 1.4 VPN server: configuration

```bash
cat > /etc/openvpn/server/server.conf <<'EOF'
port 1194
proto udp
dev tun
topology subnet
ca ca.crt
cert openvpnserver.crt
key openvpnserver.key
dh dh.pem
server 10.8.0.0 255.255.255.0
push "route 192.168.170.0 255.255.255.0"
ncp-ciphers AES-256-GCM:AES-128-GCM
auth SHA512
tls-version-min 1.2
remote-cert-tls client
keepalive 20 60
persist-key
persist-tun
user nobody
group nobody
verb 3
EOF

systemctl enable --now openvpn-server@server
```

> CentOS 8 ships OpenVPN 2.4, which uses `ncp-ciphers`. The newer `data-ciphers` option stops the service from starting.

## 1.5 VPN server: firewall

```bash
systemctl enable --now firewalld
firewall-cmd --permanent --zone=public --change-interface=ens160
firewall-cmd --permanent --zone=public --change-interface=ens224
firewall-cmd --permanent --zone=public --add-service=openvpn
firewall-cmd --permanent --zone=public --add-masquerade
firewall-cmd --permanent --zone=trusted --change-interface=tun0
firewall-cmd --reload
```

## 1.6 VPN server: create the client file

```bash
id admin &>/dev/null || useradd -m admin
passwd admin

cd /etc/openvpn/easy-rsa
OUT=/home/admin/client1.ovpn
{
printf 'client\ndev tun\nproto udp\nremote 192.168.74.83 1194\nnobind\nremote-cert-tls server\nncp-ciphers AES-256-GCM:AES-128-GCM\nauth SHA512\ntls-version-min 1.2\nverb 3\n'
echo "<ca>";   cat pki/ca.crt;                          echo "</ca>"
echo "<cert>"; openssl x509 -in pki/issued/client1.crt; echo "</cert>"
echo "<key>";  cat pki/private/client1.key;             echo "</key>"
} > "$OUT"
chown admin:admin "$OUT"
chmod 600 "$OUT"
```

## 1.7 VPN client

```bash
hostnamectl set-hostname vpnclient
dnf install -y epel-release
dnf install -y openvpn openssh-clients

scp admin@192.168.74.83:/home/admin/client1.ovpn /root/
chmod 600 /root/client1.ovpn
```

> `client1.ovpn` contains a private key. Do not share it or upload it anywhere.

---

# Part 2 – How to use it

All commands in this part run on `vpnclient`.

## 2.1 Connect

```bash
sudo openvpn --config /root/client1.ovpn
```

Wait for `Initialization Sequence Completed`. Keep this terminal open and use a second one.

## 2.2 Check the connection

```bash
ip -br a show tun0              # 10.8.0.x
ip route get 192.168.170.10     # via 10.8.0.1 dev tun0
ping -c 3 192.168.170.10
```

## 2.3 Log in to the internal server

```bash
ssh shubham@192.168.170.10
```

Type `yes` the first time, then the password. Type `exit` to come back.

Copy files through the tunnel:

```bash
scp file.txt shubham@192.168.170.10:/home/shubham/
```

## 2.4 Disconnect

Press `Ctrl+C` in the VPN terminal. The route and `tun0` are removed, and the internal server can no longer be reached.

## 2.5 Run in the background (one terminal)

```bash
sudo openvpn --config /root/client1.ovpn --daemon --log /tmp/vpn.log
sleep 5
sudo tail -n 5 /tmp/vpn.log
sudo pkill openvpn              # disconnect
```

## 2.6 Manage the server (on openvpnserver)

```bash
systemctl status openvpn-server@server
sudo systemctl restart openvpn-server@server
sudo journalctl -u openvpn-server@server -f     # live log
```

## 2.7 Add another user (on openvpnserver)

Create a separate certificate and file for each person.

```bash
cd /etc/openvpn/easy-rsa
./easyrsa gen-req client2 nopass
./easyrsa sign-req client client2
```

Then repeat step 1.6 with `client2` in place of `client1`.

## 2.8 Demonstration

| Step | VPN off | VPN on |
|---|---|---|
| `ip route get 192.168.170.10` | no `tun0` | `dev tun0` |
| `ping -c 3 192.168.170.10` | 100% loss | 0% loss |
| `ssh shubham@192.168.170.10` | fails | logs in |

On the internal server, `who` shows the session coming from `192.168.170.5`. This is expected, because the VPN server masquerades the client's traffic.

---

# Part 3 – Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Service stays `activating` | Error in config or missing file | `cd /etc/openvpn/server && openvpn --config server.conf` shows the error |
| `Unrecognized option ... data-ciphers` | OpenVPN 2.4 | Use `ncp-ciphers` |
| `--ca fails with 'ca.crt'` | Certificates not created or not copied | Repeat step 1.3 |
| `/home/admin/client1.ovpn: No such file` | `admin` user missing | `useradd -m admin` |
| `TLS key negotiation failed` | Wrong server IP or port blocked | Check `remote` line and step 1.5 |
| Ping fails after disconnecting | VPN is stopped | Connect again (2.1) |
| Connected but `.10` unreachable | Internal server network or forwarding | Check its IP and gateway; on the server `sysctl net.ipv4.ip_forward` must be `1` |

If the server's bridged IP changes, update the `remote` line in `/root/client1.ovpn`.
