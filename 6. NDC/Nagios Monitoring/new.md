# Nagios Core Installation & Administration Guide ( CentOS )

| Role | Hostname | IP |
|------|----------|----|
| Nagios Server | `nagios` | `192.168.74.73` |
| Linux Client | `client1` | `192.168.74.174` |

> Run all commands as **root** (`sudo su`). Replace the IPs with your own if they differ.

## 1. Install Nagios Core on the server

Run on **192.168.74.73**.

### 1.1 Disable SELinux and install dependencies

```bash
sed -i 's/SELINUX=.*/SELINUX=disabled/g' /etc/selinux/config
setenforce 0

dnf install -y epel-release
dnf install -y gcc glibc glibc-common wget unzip httpd php php-cli gd gd-devel \
  openssl-devel net-snmp net-snmp-utils perl make gettext autoconf automake
```

### 1.2 Build and install Nagios Core

```bash
cd /tmp
wget -O nagioscore.tar.gz https://assets.nagios.com/downloads/nagioscore/releases/nagios-4.5.14.tar.gz
tar xzf nagioscore.tar.gz
cd nagios-4.5.14/

./configure
make all
make install-groups-users
usermod -a -G nagios apache
make install
make install-commandmode
make install-config
make install-webconf
make install-daemoninit
```

### 1.3 Create the web login

```bash
htpasswd -c /usr/local/nagios/etc/htpasswd.users nagiosadmin
```

### 1.4 Start Apache and open the firewall

```bash
systemctl enable --now httpd
firewall-cmd --zone=public --add-port=80/tcp --permanent
firewall-cmd --reload
```

---

## 2. Install Nagios plugins on the server

Run on **192.168.74.73**.

### 2.1 Build the plugins

```bash
dnf install -y make gettext automake autoconf openssl-devel net-snmp net-snmp-utils

cd /tmp
wget --no-check-certificate -O nagios-plugins.tar.gz \
  https://github.com/nagios-plugins/nagios-plugins/archive/release-2.2.1.tar.gz
tar zxf nagios-plugins.tar.gz
cd nagios-plugins-release-2.2.1/

./tools/setup
./configure
make
make install
```

### 2.2 Install `check_nrpe`

```bash
dnf install -y nagios-plugins-nrpe
cp /usr/lib64/nagios/plugins/check_nrpe /usr/local/nagios/libexec/
```

If the package is not found: `dnf config-manager --set-enabled powertools` and retry.

### 2.3 Verify the config and start Nagios

```bash
/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg
systemctl enable --now nagios
systemctl status nagios
```

The verify output must end with `Total Errors: 0`.

---

## 3. Install NRPE on the client

Run on **192.168.74.174**.

### 3.1 Install packages

```bash
dnf install -y epel-release
dnf install -y nrpe nagios-plugins-disk nagios-plugins-load nagios-plugins-users \
  nagios-plugins-procs nagios-plugins-swap nagios-plugins-ping
```

> **Do not install `nagios-plugins-all` on EL8.** It fails with
> `nothing provides perl(Import::Into)` because of a broken EPEL dependency chain
> (`disk_smb`). Install only the plugins you need.

### 3.2 Allow the Nagios server

Edit `/etc/nagios/nrpe.cfg`. The file already contains a default `allowed_hosts` line.
**Edit that line. Do not add a second one**, because the last line wins.

```bash
sed -i 's/^allowed_hosts=.*/allowed_hosts=127.0.0.1,::1,192.168.74.73/' /etc/nagios/nrpe.cfg
grep -n "^allowed_hosts" /etc/nagios/nrpe.cfg     # must show exactly ONE line
```

### 3.3 Create a custom disk check script (optional example)

```bash
cat > /usr/lib64/nagios/plugins/disk_check.sh << 'EOF'
#!/bin/bash
used_space=$(df / --output=pcent | tail -1 | tr -dc '0-9')

if [ -z "$used_space" ]; then
    echo "UNKNOWN - could not read disk usage"; exit 3
elif [ "$used_space" -ge 90 ]; then
    echo "CRITICAL - $used_space% of disk space used."; exit 2
elif [ "$used_space" -ge 85 ]; then
    echo "WARNING - $used_space% of disk space used."; exit 1
else
    echo "OK - $used_space% of disk space used."; exit 0
fi
EOF
chmod +x /usr/lib64/nagios/plugins/disk_check.sh
/usr/lib64/nagios/plugins/disk_check.sh      # test: should print OK - xx%
```

Register it in `/etc/nagios/nrpe.cfg`:

```bash
echo 'command[diskcheck_script]=/usr/lib64/nagios/plugins/disk_check.sh' >> /etc/nagios/nrpe.cfg
```

### 3.4 Start NRPE and open port 5666

```bash
systemctl enable --now nrpe
systemctl restart nrpe
firewall-cmd --zone=public --add-port=5666/tcp --permanent
firewall-cmd --reload

ss -tlnp | grep 5666                      # nrpe must be listening
journalctl -u nrpe -n 5 --no-pager        # must say: Allowing connections from: ...192.168.74.73
```

---

## 4. Connect the server to the client

Run on the **server (192.168.74.73)**.

### 4.1 Test NRPE connectivity first

```bash
/usr/local/nagios/libexec/check_nrpe -H 192.168.74.174
/usr/local/nagios/libexec/check_nrpe -H 192.168.74.174 -c diskcheck_script
```

Expected: `NRPE v4.1.2`, then `OK - xx% of disk space used.`
Do not continue until both work (see [Troubleshooting](#10-troubleshooting)).

### 4.2 Enable a directory for host files

```bash
mkdir -p /usr/local/nagios/etc/servers
grep -n "^cfg_dir=/usr/local/nagios/etc/servers" /usr/local/nagios/etc/nagios.cfg \
  || echo 'cfg_dir=/usr/local/nagios/etc/servers' >> /usr/local/nagios/etc/nagios.cfg
```

### 4.3 Define the `check_nrpe` command (once only)

```bash
grep -n "command_name *check_nrpe" /usr/local/nagios/etc/objects/commands.cfg \
  || cat >> /usr/local/nagios/etc/objects/commands.cfg << 'EOF'

define command {
    command_name    check_nrpe
    command_line    $USER1$/check_nrpe -H $HOSTADDRESS$ -c $ARG1$
}
EOF
```

### 4.4 Define the client host and services

```bash
cat > /usr/local/nagios/etc/servers/client1.cfg << 'EOF'
define host {
    use                     linux-server
    host_name               client1
    alias                   Client 1
    address                 192.168.74.174
}

define service {
    use                     generic-service
    host_name               client1
    service_description     PING
    check_command           check_ping!100.0,20%!500.0,60%
}

define service {
    use                     generic-service
    host_name               client1
    service_description     Custom Disk Checker
    check_command           check_nrpe!diskcheck_script
}
EOF
```

### 4.5 Verify and reload

```bash
chown -R nagios:nagios /usr/local/nagios/etc/servers
/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg
systemctl restart nagios
```

---

## 5. Access the web interface

| Item | Value |
|------|-------|
| URL | `http://192.168.74.73/nagios` |
| Username | `nagiosadmin` |
| Password | the one you set with `htpasswd` |

Useful pages (left menu):

| Menu | What it shows |
|------|---------------|
| **Hosts** | All hosts and their UP/DOWN state |
| **Services** | All services and their OK/WARNING/CRITICAL state |
| **Problems → Unhandled** | Everything currently failing |
| **Map** | Network topology |
| **Reports / Alerts** | History and notifications |

Newly added hosts show `PENDING` for a minute or two, then `UP`.
Press **Ctrl+F5** if the page looks stale.

### Change or add a web user

```bash
htpasswd /usr/local/nagios/etc/htpasswd.users nagiosadmin     # change password
htpasswd /usr/local/nagios/etc/htpasswd.users newuser         # add a user (no -c!)
```

> `-c` **creates a new file** and wipes existing users. Use it only the first time.

To let a new user see everything, add the name to `authorized_for_*` lines in
`/usr/local/nagios/etc/cgi.cfg` (e.g. `authorized_for_all_services=nagiosadmin,newuser`),
then `systemctl restart httpd`.

---

## 6. Add a new Linux host

### Step A: On the new client

```bash
dnf install -y epel-release
dnf install -y nrpe nagios-plugins-disk nagios-plugins-load nagios-plugins-users \
  nagios-plugins-procs nagios-plugins-swap nagios-plugins-ping

sed -i 's/^allowed_hosts=.*/allowed_hosts=127.0.0.1,::1,192.168.74.73/' /etc/nagios/nrpe.cfg
systemctl enable --now nrpe
firewall-cmd --zone=public --add-port=5666/tcp --permanent
firewall-cmd --reload
```

### Step B: Test from the server

```bash
/usr/local/nagios/libexec/check_nrpe -H NEW_CLIENT_IP
```

### Step C: Create the host file on the server

One file per host. Copy this template, replace `NEW_HOSTNAME` and `NEW_CLIENT_IP`:

```bash
cat > /usr/local/nagios/etc/servers/NEW_HOSTNAME.cfg << 'EOF'
define host {
    use                     linux-server
    host_name               NEW_HOSTNAME
    alias                   Description of the host
    address                 NEW_CLIENT_IP
}

define service {
    use                     generic-service
    host_name               NEW_HOSTNAME
    service_description     PING
    check_command           check_ping!100.0,20%!500.0,60%
}

define service {
    use                     generic-service
    host_name               NEW_HOSTNAME
    service_description     CPU Load
    check_command           check_nrpe!check_load
}

define service {
    use                     generic-service
    host_name               NEW_HOSTNAME
    service_description     Current Users
    check_command           check_nrpe!check_users
}

define service {
    use                     generic-service
    host_name               NEW_HOSTNAME
    service_description     Total Processes
    check_command           check_nrpe!check_total_procs
}
EOF
```

### Step D: Verify and reload

```bash
chown -R nagios:nagios /usr/local/nagios/etc/servers
/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg
systemctl reload nagios      # or: systemctl restart nagios
```

### Optional: group hosts with a hostgroup

```
define hostgroup {
    hostgroup_name      linux-servers
    alias               Linux Servers
    members             client1,NEW_HOSTNAME
}
```

Save this in any `.cfg` file under `/usr/local/nagios/etc/servers/`.

### Rules to avoid errors

- `host_name` must be **unique** across all files.
- Every `service` must have a `service_description`, unique per host.
- Always run the `-v` verify before restarting.
- Do not add the same host in two files.

---

## 7. Add monitoring services

A service has two parts:

1. **Client side** (for NRPE checks): a `command[...]` line in `/etc/nagios/nrpe.cfg`
2. **Server side**: a `define service` block in the host's `.cfg` file

### 7.1 Services that need nothing on the client

These run from the server directly against the client's IP.

```
# SSH
define service {
    use                     generic-service
    host_name               client1
    service_description     SSH
    check_command           check_ssh
}

# HTTP (web server on the client)
define service {
    use                     generic-service
    host_name               client1
    service_description     HTTP
    check_command           check_http
}

# Any TCP port (example: MySQL 3306)
define service {
    use                     generic-service
    host_name               client1
    service_description     MySQL Port
    check_command           check_tcp!3306
}
```

`check_ssh`, `check_http` and `check_tcp` are defined in the default `commands.cfg`.

### 7.2 Services checked through NRPE (CPU, disk, memory, processes)

**Client** (`/etc/nagios/nrpe.cfg`): add the command, then `systemctl restart nrpe`

```
command[check_root_disk]=/usr/lib64/nagios/plugins/check_disk -w 20% -c 10% -p /
command[check_swap]=/usr/lib64/nagios/plugins/check_swap -w 20% -c 10%
command[check_load]=/usr/lib64/nagios/plugins/check_load -r -w .15,.10,.05 -c .30,.25,.20
command[check_total_procs]=/usr/lib64/nagios/plugins/check_procs -w 150 -c 200
command[check_users]=/usr/lib64/nagios/plugins/check_users -w 5 -c 10
```

Most of these already exist in the default `nrpe.cfg`. Search before adding:
`grep -n "^command\[" /etc/nagios/nrpe.cfg`

**Server** (`/usr/local/nagios/etc/servers/client1.cfg`):

```
define service {
    use                     generic-service
    host_name               client1
    service_description     Root Disk Usage
    check_command           check_nrpe!check_root_disk
}
```

Then:

```bash
/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg
systemctl reload nagios
```

Test the command directly before adding it to Nagios:

```bash
/usr/local/nagios/libexec/check_nrpe -H 192.168.74.174 -c check_root_disk
```

### 7.3 Monitor a systemd service (example: httpd)

**Client:**

```bash
cat > /usr/lib64/nagios/plugins/check_service.sh << 'EOF'
#!/bin/bash
SVC="$1"
if systemctl is-active --quiet "$SVC"; then
    echo "OK - $SVC is running"; exit 0
else
    echo "CRITICAL - $SVC is not running"; exit 2
fi
EOF
chmod +x /usr/lib64/nagios/plugins/check_service.sh
echo 'command[check_httpd_service]=/usr/lib64/nagios/plugins/check_service.sh httpd' >> /etc/nagios/nrpe.cfg
systemctl restart nrpe
```

**Server:**

```
define service {
    use                     generic-service
    host_name               client1
    service_description     Apache Service
    check_command           check_nrpe!check_httpd_service
}
```

### 7.4 Service state reference

| Exit code | State | Colour |
|-----------|-------|--------|
| 0 | OK | Green |
| 1 | WARNING | Yellow |
| 2 | CRITICAL | Red |
| 3 | UNKNOWN | Orange |

Any custom script must print one line of text and exit with one of these codes.

### 7.5 Remove a host or service

Delete the block (or the whole `.cfg` file) from `/usr/local/nagios/etc/servers/`,
then verify and reload:

```bash
/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg && systemctl reload nagios
```

---

## 8. Add a Windows host (NCPA)

### On the Windows server

1. Download the NCPA agent from <https://www.nagios.org/ncpa>.
2. Install it (install the Visual C++ redistributable first if prompted).
3. During install, set a **token** (example: `mytoken`) and note it. The agent listens on port **5693**.
4. Allow TCP **5693** in Windows Firewall.

### On the Nagios server

```bash
dnf install -y python3
cd /tmp
wget https://assets.nagios.com/downloads/ncpa/check_ncpa.tar.gz
tar xvf check_ncpa.tar.gz
mv check_ncpa.py /usr/local/nagios/libexec/
chown nagios:nagios /usr/local/nagios/libexec/check_ncpa.py
chmod 775 /usr/local/nagios/libexec/check_ncpa.py
/usr/local/nagios/libexec/check_ncpa.py -V
```

If it fails with a python error, change the first line of the script to `#!/usr/bin/python3`.

Add the command to `/usr/local/nagios/etc/objects/commands.cfg`:

```
define command {
    command_name    check_ncpa
    command_line    $USER1$/check_ncpa.py -H $HOSTADDRESS$ $ARG1$
}
```

Create `/usr/local/nagios/etc/servers/win-server1.cfg`:

```
define host {
    use                     windows-server
    host_name               win-server1
    alias                   Windows Server 1
    address                 WINDOWS_IP
    check_command           check_ncpa!-t 'mytoken' -P 5693 -M system/agent_version
}

define service {
    use                     generic-service
    host_name               win-server1
    service_description     CPU Usage
    check_command           check_ncpa!-t 'mytoken' -P 5693 -M cpu/percent -w 20 -c 40 -q 'aggregate=avg'
}

define service {
    use                     generic-service
    host_name               win-server1
    service_description     Memory Usage
    check_command           check_ncpa!-t 'mytoken' -P 5693 -M memory/virtual -w 50 -c 80 -u G
}

define service {
    use                     generic-service
    host_name               win-server1
    service_description     Process Count
    check_command           check_ncpa!-t 'mytoken' -P 5693 -M processes -w 150 -c 200
}
```

Verify and reload as usual. The `windows-server` template exists in `templates.cfg`; if you
get a "template not found" error, use `linux-server` instead.

---

## 9. Email notifications

```bash
dnf install -y postfix mailx
systemctl enable --now postfix
```

Set the contact address in `/usr/local/nagios/etc/objects/contacts.cfg`:

```
define contact {
    contact_name            nagiosadmin
    use                     generic-contact
    alias                   Nagios Admin
    email                   you@example.com
}
```

Test mail from the server:

```bash
echo "Nagios test mail" | mail -s "Nagios test" you@example.com
```

Then verify and restart Nagios. If the server cannot send mail directly, configure
Postfix to relay through your SMTP provider (`relayhost` in `/etc/postfix/main.cf`).

---

