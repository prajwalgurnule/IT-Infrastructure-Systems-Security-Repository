
# Assignment 03 - Snort Installation and Configuration


## Assignment 03 - TASK

- [x] Install and configure Snort.
- [x] Detect ping to 8.8.8.8.
- [x] Detect Facebook website attempt.
- [x] Detect Instagram website attempt.
- [x] Detect ICMP packets larger than 128 bytes.
- [x] Detect ICMP packets with TTL less than 5.
- [x] Detect port scanning using detection_filter.
- [x] Detect ping flooding using detection_filter.
- [x] Configure Snort as a systemd service.


## 1. Install Snort Dependencies

```bash
sudo dnf install -y epel-release
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --set-enabled crb

sudo dnf install -y gcc gcc-c++ libnetfilter_queue-devel git flex bison zlib zlib-devel pcre pcre-devel libdnet libdnet-devel libnghttp2 wget xz-devel
```

## 2. Download and Install Snort

```bash
cd ~
sudo wget https://www.snort.org/downloads/snort/snort-2.9.20-1.f35.x86_64.rpm
sudo dnf install -y ./snort-2.9.20-1.f35.x86_64.rpm
```

Check installation:

```bash
sudo snort -V
```

If required, create the library symlink after verifying the target exists:

```bash
ls -l /usr/lib64/libdnet.so*
sudo ln -s /usr/lib64/libdnet.so.1.0.1 /usr/lib64/libdnet.1
```

## 3. Configure Snort

Open the configuration file:

```bash
sudo vi /etc/snort/snort.conf
```

Configure your LAN network:

```conf
ipvar HOME_NET 192.168.72.0/24
ipvar EXTERNAL_NET !$HOME_NET
```

Configure rule paths:

```conf
var RULE_PATH /etc/snort/rules
var SO_RULE_PATH /etc/snort/so_rules
var PREPROC_RULE_PATH /etc/snort/preproc_rules

var WHITE_LIST_PATH /etc/snort/rules
var BLACK_LIST_PATH /etc/snort/rules
```

Configure unified2 logging:

```conf
output unified2: filename snort.log, limit 128
```

At the end of the configuration file add:

```conf
include $RULE_PATH/local.rules
```

Save the file.

## 4. Create Rule Files

```bash
sudo touch /etc/snort/rules/white_list.rules
sudo touch /etc/snort/rules/black_list.rules
sudo touch /etc/snort/rules/local.rules

sudo mkdir -p /usr/local/lib/snort_dynamicrules

sudo chown -R snort:snort /usr/local/lib/snort_dynamicrules
```

## 5. Configure Local Rules

Open the local rules file:

```bash
sudo vi /etc/snort/rules/local.rules

# add following rule.

alert icmp $HOME_NET any -> $EXTERNAL_NET any (msg:"Ping from LAN"; sid:1000001; rev:001;)
```

Add the following rules.

### Rule 1: Detect Ping to Google DNS (8.8.8.8)

```snort
alert icmp $HOME_NET any -> 8.8.8.8 any (msg:"Pinging to Google"; sid:1000002; rev:1;)
```

Test:

```bash
ping -c 4 8.8.8.8
```

Expected alert:

```text
Pinging to Google
```

### Rule 2: Detect Facebook Website Attempt

```snort
alert udp 192.168.72.20 53 -> $HOME_NET any (msg:"Trying Facebook Access"; content:"facebook"; nocase; sid:1000003; rev:1;)
```

Test:

```bash
nslookup facebook.com
```

Expected alert:

```text
Trying Facebook Access
```

### Rule 3: Detect Instagram Website Attempt

```snort
alert udp 192.168.72.20 53 -> $HOME_NET any (msg:"Trying Instagram Access"; content:"instagram"; nocase; sid:1000004; rev:1;)
```

Test:

```bash
nslookup instagram.com
```

Expected alert:

```text
Trying Instagram Access
```

### Rule 4: Detect ICMP Packets Larger Than 128 Bytes

```snort
alert icmp any any -> $HOME_NET any (msg:"Possible Ping of Death"; dsize:>128; sid:1000005; rev:1;)
```

Test:

```bash
ping -c 4 -s 255 192.168.72.20
```

Expected alert:

```text
Possible Ping of Death
```

### Rule 5: Detect ICMP Packets with TTL Less Than 5

```snort
alert icmp any any -> $HOME_NET any (msg:"Vulnerable TTL Value"; ttl:<5; sid:1000006; rev:1;)
```

Test:

```bash
ping -c 4 -t 3 192.168.72.20
```

Expected alert:

```text
Vulnerable TTL Value
```

### Rule 6: Detect Port Scanning Activity Using Detection Filter

```snort
alert tcp any any -> $HOME_NET any (msg:"Possible Port Scanning"; flags:S; detection_filter:track by_src, count 20, seconds 3; sid:1000007; rev:1;)
```

Install Nmap:

```bash
sudo dnf install -y nmap
```

Test on an authorized lab machine:

```bash
sudo nmap -sS -Pn -p 1-100 192.168.72.20
```

Expected alert:

```text
Possible Port Scanning
```

### Rule 7: Detect Ping Flood Using Detection Filter

```snort
alert icmp any any -> $HOME_NET any (msg:"Possible Ping Flood"; detection_filter:track by_src, count 15, seconds 5; sid:1000008; rev:1;)
```

Install hping3 if available:

```bash
sudo dnf install -y hping3
```

Test with a limited number of packets:

```bash
sudo hping3 --icmp -c 30 -i u100000 192.168.72.20
```

Expected alert:

```text
Possible Ping Flood
```

**Note:** Only perform port scanning and high-rate traffic tests in an authorized lab environment.

## 6. Validate Snort Configuration

```bash
sudo snort -T -c /etc/snort/snort.conf
```

Expected output:

```text
Snort successfully validated the configuration!
```

## 7. Run Snort

Find your network interface:

```bash
ip -br address
```

Start Snort (replace ens160 with your actual interface):

```bash
sudo snort -A console -i ens160 -c /etc/snort/snort.conf -q
```

Snort is now monitoring network traffic.

Open another terminal and run the test commands.

Stop Snort:

```text
Ctrl + C
```

## 8. Configure Snort as a Systemd Service

Create the service file:

```bash
sudo vi /etc/systemd/system/snort.service
```

Add:

```ini
[Unit]
Description=Snort 2.9 IDS
After=network.target

[Service]
Type=simple
User=root
Group=root
ExecStart=/usr/sbin/snort -A fast -q -c /etc/snort/snort.conf -i ens160
ExecStop=/bin/kill -SIGINT $MAINPID
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

Reload systemd:

```bash
sudo systemctl daemon-reload
```

Start Snort:

```bash
sudo systemctl start snort
```

Check service status:

```bash
sudo systemctl status snort
```

Enable Snort at boot:

```bash
sudo systemctl enable snort
```

## 9. Useful Service Commands

Stop Snort:

```bash
sudo systemctl stop snort
```

Restart Snort:

```bash
sudo systemctl restart snort
```

Check status:

```bash
sudo systemctl status snort
```

View logs:

```bash
sudo journalctl -u snort -n 50 --no-pager
```

Monitor logs continuously:

```bash
sudo journalctl -u snort -f
```

## 10. Troubleshooting Commands

Check Snort version:

```bash
sudo snort -V
```

Check network interfaces:

```bash
ip -br address
```

Check routing:

```bash
ip route
```

Validate configuration:

```bash
sudo snort -T -c /etc/snort/snort.conf
```

Check SELinux status:

```bash
getenforce
```

---
