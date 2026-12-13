# Stateful Inspection Firewall Lab -- CentOS 9

## 1. Lab topology

  -----------------------------------------------------------------------
  Device                              IP address
  ----------------------------------- -----------------------------------
  Firewall LAN                        `192.168.125.5`

  Firewall WAN                        `192.168.1.17`

  Client 1                            `192.168.125.10`

  Client 2                            `192.168.125.20`

  Current-network DNS (as shown on    `192.168.1.1`
  Client1)                            

  Assignment DNS (use only in the     `192.168.72.20`
  original assignment network)        

  Client1-only ping destination       `192.168.74.254`
  -----------------------------------------------------------------------

> **Important:** Use the DNS address reachable in the network you are
> currently connected to. `192.168.1.1` was configured on Client1 in the
> current setup. `192.168.72.20` belongs to the assignment scenario; do
> not use it unless that server is reachable in that lab network.

------------------------------------------------------------------------

## 2. Set hostnames

Run the appropriate command on each machine.

### Firewall

``` bash
sudo hostnamectl set-hostname firewall
hostnamectl
hostname
```

### Client 1

``` bash
sudo hostnamectl set-hostname client1
hostnamectl
hostname
```

### Client 2

``` bash
sudo hostnamectl set-hostname client2
hostnamectl
hostname
```

------------------------------------------------------------------------

## 3. Enable IPv4 forwarding on the firewall

This allows the CentOS firewall to route packets between its LAN and WAN
interfaces.

### Enable immediately

``` bash
sudo sysctl -w net.ipv4.ip_forward=1
```

### Make it persistent after reboot

``` bash
echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-ipforward.conf
sudo sysctl --system
```

### Verify

``` bash
sysctl net.ipv4.ip_forward
cat /proc/sys/net/ipv4/ip_forward
```

Expected value: `1`.

------------------------------------------------------------------------

## 4. Identify firewall interfaces and routing

Do not assume interface names such as `ens160` or `ens192`; identify
them first.

``` bash
ip -br addr
ip route
ip route get 1.1.1.1
ip route get 192.168.1.1
```

The interface used for the default route is normally the WAN-facing
interface. Confirm it before using it in NAT rules.

------------------------------------------------------------------------

## 5. Configure NAT for client internet access

Replace `WAN_INTERFACE` with the actual WAN interface name found above.

``` bash
sudo iptables -t nat -A POSTROUTING -s 192.168.125.0/24 -o WAN_INTERFACE -j MASQUERADE
```

Verify NAT:

``` bash
sudo iptables -t nat -L -n -v --line-numbers
```

This is source NAT (MASQUERADE), not inbound port forwarding. The
upstream network must also have a working route/internet connection.

------------------------------------------------------------------------

## 6. Correct FORWARD rule order

A broad REJECT rule must be **last**. Any ACCEPT rules placed below it
will never be reached.

### Remove the existing blanket REJECT rule

Run this only if the exact rule exists:

``` bash
sudo iptables -D FORWARD -j REJECT --reject-with icmp-host-prohibited
```

### Allow return traffic for established connections

``` bash
sudo iptables -I FORWARD 1 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
```

### Allow DNS through the firewall

For the **current network** where Client1 uses DNS `192.168.1.1`:

``` bash
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 192.168.1.1 -p udp --dport 53 -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 192.168.1.1 -p tcp --dport 53 -j ACCEPT
```

For the **original assignment network**, use these instead if
`192.168.72.20` is the reachable DNS server:

``` bash
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 192.168.72.20 -p udp --dport 53 -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 192.168.72.20 -p tcp --dport 53 -j ACCEPT
```

DNS response packets are handled by the `ESTABLISHED,RELATED` rule
above.

### Allow HTTPS to the destination IPs already identified in this lab

These are the IP-based HTTPS rules shown in the lab firewall
configuration. IP addresses for websites/CDNs can change; refresh DNS
results and update rules when needed.

``` bash
# Client 1
sudo iptables -A FORWARD -s 192.168.125.10 -d 34.235.198.240 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 52.200.142.250 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 151.101.192.223 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 151.101.0.223 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 151.101.128.223 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 151.101.64.223 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 103.102.166.224 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.10 -d 23.9.223.134 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT

# Client 2
sudo iptables -A FORWARD -s 192.168.125.20 -d 150.171.109.129 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.20 -d 196.1.1.172 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.20 -d 66.116.209.188 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT

# Shared destinations (both clients)
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 142.250.143.139 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 142.250.143.138 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 142.250.143.101 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 142.250.143.113 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 142.250.143.102 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 142.250.143.100 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 103.209.97.9 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 172.65.90.9 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 172.65.90.10 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 172.65.90.8 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
sudo iptables -A FORWARD -s 192.168.125.0/24 -d 172.65.90.11 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT
```

### Allow ping from Client1 only

``` bash
sudo iptables -A FORWARD -s 192.168.125.10 -d 192.168.74.254 -p icmp --icmp-type echo-request -j ACCEPT
```

### Add the final block rule last

``` bash
sudo iptables -A FORWARD -j REJECT --reject-with icmp-host-prohibited
```

> If the FORWARD chain uses policy `DROP`, the final REJECT rule is
> optional. Do not add multiple blanket REJECT rules. Check the current
> rules before repeating commands, because repeated `-A` commands create
> duplicate rules.

------------------------------------------------------------------------

## 7. Optional: inbound port forwarding (DNAT)

Use this only when an external host must reach a service running on an
internal LAN machine. Example: forward TCP port `8080` arriving on the
firewall WAN to a web server at `192.168.125.10:80`.

Replace `WAN_INTERFACE` with the actual WAN interface:

``` bash
sudo iptables -t nat -A PREROUTING -i WAN_INTERFACE -p tcp --dport 8080 -j DNAT --to-destination 192.168.125.10:80
sudo iptables -A FORWARD -p tcp -d 192.168.125.10 --dport 80 -m conntrack --ctstate NEW,ESTABLISHED,RELATED -j ACCEPT
```

Verify:

``` bash
sudo iptables -t nat -L PREROUTING -n -v --line-numbers
sudo iptables -L FORWARD -n -v --line-numbers
```

This example is optional and will work only if the upstream network
routes the incoming connection to the firewall and the target service is
listening. Do not add it unless inbound access is required.

------------------------------------------------------------------------

## 8. Verify firewall configuration

Run on the firewall:

``` bash
sudo iptables -L FORWARD -n -v --line-numbers
sudo iptables -S FORWARD
sudo iptables -t nat -L -n -v --line-numbers
sysctl net.ipv4.ip_forward
ip route
```

Check that: - `ESTABLISHED,RELATED` ACCEPT is above the final REJECT. -
DNS and permitted HTTPS rules are above the final REJECT. - Client1's
ICMP echo-request rule is present. - The final REJECT is at the
bottom. - IPv4 forwarding reports `net.ipv4.ip_forward = 1`. - NAT uses
the correct WAN interface.

------------------------------------------------------------------------

## 9. Verify from Client1

``` bash
hostnamectl
hostname -I
nmcli dev show | grep -E 'IP4.DNS|IP4.GATEWAY'
ping -c 4 192.168.125.5
nslookup python.org 192.168.1.1
curl -I --connect-timeout 5 https://python.org
curl -I --connect-timeout 5 https://redhat.com
curl -I --connect-timeout 5 https://wikipedia.org
curl -I --connect-timeout 5 https://ibm.com
ping -c 4 192.168.74.254
```

For the original assignment network, replace the DNS server in
`nslookup` with `192.168.72.20` if that is the DNS server reachable
there.

## 10. Verify from Client2

``` bash
hostnamectl
hostname -I
nmcli dev show | grep -E 'IP4.DNS|IP4.GATEWAY'
nslookup microsoft.com 192.168.1.1
curl -I --connect-timeout 5 https://microsoft.com
curl -I --connect-timeout 5 https://cdac.in
curl -I --connect-timeout 5 https://micromax.in
ping -c 4 192.168.74.254
```

Client2 should not be permitted to ping `192.168.74.254` by the stated
assignment rule.

------------------------------------------------------------------------

## 11. Verify rule counters

After generating traffic from a client, run on the firewall:

``` bash
sudo iptables -L FORWARD -n -v --line-numbers
```

The packet (`pkts`) and byte (`bytes`) counters should increase on rules
that match the test traffic. If the REJECT counter increases, the
traffic reached the final blocking rule.

------------------------------------------------------------------------

## 12. Troubleshooting checks

### Check DNS reachability from a client

``` bash
ping -c 4 192.168.1.1
nslookup python.org 192.168.1.1
```

### Check route from firewall to DNS server

``` bash
ip route get 192.168.1.1
```

For the original assignment DNS:

``` bash
ip route get 192.168.72.20
```

### Check firewall interfaces

``` bash
ip -br addr
```

### Check whether firewalld is running

``` bash
sudo systemctl is-active firewalld
```

Avoid mixing independently managed firewalld rules with manually managed
iptables rules. Make changes using the firewall manager selected for the
lab.

### Important note about domain-name filtering

iptables rules match IP addresses, not the website's domain name in the
way a web proxy does. A command using `-d domain-name` resolves the name
when the rule is inserted; it does not continuously track DNS changes.
Websites may use multiple changing CDN IPs and may contact additional
domains. Therefore, IP-based rules may need updating and do not
guarantee perfect domain-only filtering. For reliable domain-based web
filtering, use an appropriate proxy or DNS/web-filtering solution.

### Save rules (optional; verify persistence method on your CentOS 9 installation)

``` bash
sudo iptables-save
```

Saving output to a file:

``` bash
sudo iptables-save | sudo tee /root/iptables-backup.rules
```

Restore from that backup:

``` bash
sudo iptables-restore < /root/iptables-backup.rules
```
