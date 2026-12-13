# iptables `recent` Module: Track and Auto-Ban Attackers

> **One-line summary:** `recent` remembers source IPs in a list. You can record attempts, count them in a time window, and **automatically ban** repeat offenders.

---

## What You'll Learn
- How `--set`, `--rcheck`, `--update` and `--hitcount` work
- How to build a "10 attempts in 10 seconds = banned for 60 seconds" rule set
- How to view and clear the ban list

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

## Step 2 — Concept: The Flags

| Flag | What it does |
|------|--------------|
| `--set` | Add the source IP (with a timestamp) to the list |
| `--rcheck` | Check if the IP is in the list. **No** timestamp update |
| `--update` | Check **and** refresh the timestamp (extends the ban) |
| `--seconds N` | Only count entries newer than N seconds |
| `--hitcount N` | Only match if the IP has **at least N** entries |
| `--remove` | Delete the IP from the list |

**Our plan uses two lists:**
- `TRACK`: records every new connection attempt
- `BANNED`: IPs that went too fast

---

## Step 3 — Apply the Rules

Order is critical. Run these **in this order**:

```bash
# 1) Already banned in the last 60s? Drop immediately.
iptables -A FORWARD -p tcp -d 192.168.125.15 --dport 10000 --syn \
         -m recent --name BANNED --rcheck --seconds 60 -j DROP

# 2) 10+ attempts in the last 10s? Add to BANNED and drop.
iptables -A FORWARD -p tcp -d 192.168.125.15 --dport 10000 --syn \
         -m recent --name TRACK --rcheck --seconds 10 --hitcount 10 \
         -m recent --name BANNED --set -j DROP

# 3) Otherwise, record this attempt.
iptables -A FORWARD -p tcp -d 192.168.125.15 --dport 10000 --syn \
         -m recent --name TRACK --set

# 4) Accept the connection.
iptables -A FORWARD -p tcp -d 192.168.125.15 --dport 10000 -j ACCEPT
```

**Flow of one new connection:**
```
New SYN --> in BANNED? --yes--> DROP
              |no
              v
        10+ hits in 10s? --yes--> add to BANNED + DROP
              |no
              v
        record in TRACK --> ACCEPT
```

> Note: To make the ban *sticky* (every attempt during the ban resets the timer), change rule 1 from `--rcheck` to `--update`.

---

## Step 4 — Test It

**From Kali:**
```bash
for i in $(seq 1 30); do curl -s -o /dev/null -m 2 http://192.168.74.166; done
curl -m 5 http://192.168.74.166     # should now time out (banned)
```

**On the Firewall:**
```bash
cat /proc/net/xt_recent/TRACK        # recent attempts
cat /proc/net/xt_recent/BANNED       # banned IPs
```
Expected: After ~10 fast attempts, `192.168.74.109` appears in `BANNED` and requests time out. After 60 seconds without activity it works again.

**Manually unban an IP:**
```bash
echo -192.168.74.109 > /proc/net/xt_recent/BANNED
```
(note the `-` in front of the IP)

**Clear a list completely:**
```bash
echo / > /proc/net/xt_recent/BANNED
```
