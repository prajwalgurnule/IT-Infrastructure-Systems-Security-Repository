# iptables `hashlimit` Module: Per-IP Rate Limiting

> **One-line summary:** `hashlimit` works like `limit`, but keeps a **separate bucket for every source IP**. One noisy client no longer affects everyone else.

---

## What You'll Learn
- The difference between `limit` and `hashlimit`
- How to rate-limit new connections per source IP
- How to inspect the hash table

---

## Network Topology

| Role | IP | Notes |
|------|----|-------|
| Web Server | `192.168.125.15` | Python HTTP server on port `10000` |
| Firewall | `192.168.74.166` | Linux `iptables` (NAT + filtering) |
| Attacker (Kali) | `192.168.74.109` | Generates the attack traffic |

```
[Kali 192.168.74.109] --:80--> [Firewall 192.168.74.166] --:10000--> [Web Server 192.168.125.15]
                                  DNAT + filter rules
```

> Note: **Key idea:** DNAT happens in `PREROUTING`, *before* the `FORWARD` chain. So inside `FORWARD`, the packet's destination is already `192.168.125.15:10000`, and that is what our rules match.

---

## Step 1 — Base Setup (NAT & Forwarding)

**On the Web Server (`192.168.125.15`):**
```bash
python3 -m http.server 10000
```

**On the Firewall (`192.168.74.166`), as `root`:**
```bash
# Enable IP forwarding (required for NAT)
sysctl -w net.ipv4.ip_forward=1

# Flush old rules
iptables -F FORWARD
iptables -t nat -F PREROUTING
iptables -t nat -F POSTROUTING

# NAT: port 80 -> web server port 10000
iptables -t nat -A PREROUTING  -p tcp --dport 80 -j DNAT --to-destination 192.168.125.15:10000
iptables -t nat -A POSTROUTING -d 192.168.125.15 -p tcp --dport 10000 -j MASQUERADE

# Allow return traffic (CRITICAL - without this, replies are lost)
iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
```

**Check it works (from Kali):**
```bash
curl -I http://192.168.74.166
```
Expected: You should get `HTTP/1.0 200 OK`.

---

## Step 2 — Concept: `limit` vs `hashlimit`

| | `limit` | `hashlimit` |
|--|---------|-------------|
| Bucket | **One** shared bucket | **One per** source IP (or other key) |
| Attacker impact | Hurts everyone | Hurts only the attacker |
| Best for | Quick global protection | Fair, targeted protection |

---

## Step 3 — Apply the Rules

```bash
# Drop NEW connections from an IP that exceeds 5/second (burst 10)
iptables -A FORWARD -p tcp -d 192.168.125.15 --dport 10000 --syn \
         -m hashlimit --hashlimit-name http_rate \
         --hashlimit-mode srcip \
         --hashlimit-above 5/second --hashlimit-burst 10 \
         -j DROP

# Everyone else is accepted
iptables -A FORWARD -p tcp -d 192.168.125.15 --dport 10000 -j ACCEPT
```

## Step 4 — Test It

**From Kali (fast requests):**
```bash
ab -n 500 -c 20 http://192.168.74.166/
```
or:
```bash
for i in $(seq 1 100); do curl -s -o /dev/null -w "%{http_code}\n" http://192.168.74.166; done
```

**From another machine (normal user):** `curl http://192.168.74.166` should keep working. 

**On the Firewall:**
```bash
cat /proc/net/ipt_hashlimit/http_rate        # per-IP entries
iptables -L FORWARD -n -v --line-numbers     # DROP counter rising?
```
