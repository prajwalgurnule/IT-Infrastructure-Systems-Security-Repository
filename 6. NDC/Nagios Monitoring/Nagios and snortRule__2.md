========================================================================

SNORT RULE SYNTAX \& OPTIONS CHEAT SHEET (TCP FLAGS: S, F, SF)

========================================================================



**## 1. General Rule Template**

**action protocol src\_ip src\_port -> dst\_ip dst\_port (sid:1000001; msg:"Alert Message"; content:"text"; nocase; content:"|90 90|"; dsize:>128; ttl:<10; flags:S; detection\_filter:track by\_src, count 50, seconds 40;)**



**## 2. Rule Header Fields (Before Parentheses)**

\-> action   : alert (log \& alert), drop / block (block in IPS mode), pass (ignore)

\-> protocol : tcp, udp, icmp, ip

\-> src\_ip   : Source IP/CIDR (e.g., 192.168.74.190, $HOME\_NET, $EXTERNAL\_NET, any)

\-> src\_port : Source port (e.g., 68, 1024:65535, any; use 'any' for ICMP)

\-> ->       : Direction (-> = Source to Destination; <> = Bidirectional)

\-> dst\_ip   : Destination IP/CIDR (e.g., 192.168.74.208, $HOME\_NET, any)

\-> dst\_port : Destination port (e.g., 80, 22, \[80,443], any)



**## 3. Rule Options Inside Parentheses ( ... )**

\-> sid:1000001;   : Unique Snort Rule ID (custom rules MUST be >= 1000000)

\-> msg:"...";     : Human-readable alert message shown in logs/alerts

\-> content:"..."; : Matches ASCII string in payload (e.g., content:"facebook";)

\-> nocase;        : Makes preceding 'content' match case-insensitive

\-> content:"|..|";: Matches raw HEX bytes inside pipes (Snort uses content:"|41 42|"; rather than a separate hex: keyword)

\-> dsize:>128;    : Checks payload data size in bytes (<, >, =, or range 100<>500)

\-> ttl:<10;       : Checks IP Time-To-Live header value (e.g., ttl:<10; for traceroute)

\-> detection\_filter:track by\_src, count 50, seconds 40;

&#x20;                 : Alerts once rate exceeds 'count' packets within 'seconds'

&#x20;                 : Use 'track by\_src' (per attacker IP) or 'track by\_dst' (DDoS per target IP)



**## 4. TCP Flags Option (`flags:...;` — For `tcp` Protocol Only)**

**-> TCP Flag Codes: S = SYN | A = ACK | F = FIN | R = RST | P = PSH | U = URG | 0 = No Flags (NULL)**



\-> flags:S;       : Matches TCP SYN packet (Nmap stealth SYN scan -sS or connect scan -sT)

\-> flags:F;       : Matches TCP FIN packet (Nmap stealth FIN scan -sF)

\-> flags:SF;      : Matches illegal SYN+FIN combination (evasion / OS fingerprinting probe)

\-> flags:FPU;     : Matches FIN+PSH+URG (Nmap Xmas Tree scan -sX)

\-> flags:0;       : Matches packet with NO flags set (Nmap NULL scan -sN)



**## 5. Ready-to-Use TCP Flag Rule Examples**

\-> Detect TCP SYN Port Scan (`flags:S;`):

&#x20;  alert tcp any any -> $HOME\_NET any (sid:1000001; msg:"TCP SYN Port Scan"; flags:S; detection\_filter:track by\_src, count 50, seconds 40;)



\-> Detect TCP FIN Stealth Scan (`flags:F;`):

&#x20;  alert tcp any any -> $HOME\_NET any (sid:1000002; msg:"TCP FIN Stealth Scan"; flags:F; detection\_filter:track by\_src, count 50, seconds 40;)



\-> Detect Abnormal SYN+FIN Packet (`flags:SF;`):

&#x20;  alert tcp any any -> $HOME\_NET any (sid:1000003; msg:"Abnormal TCP SYN+FIN Flag Combination"; flags:SF; rev:1;)




















Routers Switches











\## 3. Nagios Monitoring Architecture Diagram (ASCII)



&#x20;                                               \[ Agents \& Plugins ]

&#x20;                                               (NCPA / NRPE)

&#x20;                                               - check\_cpu

&#x20;                                               - check\_memory

&#x20;                                               - check\_disk

&#x20;                                                     |

&#x20; +-----------------------+                           v



&#x20; |     NAGIOS SERVER     |               +-----------------------+

&#x20; |                       |  Queries /    |       DB SERVER       |

&#x20; |  - Host List:         |  Polls        |  +-----------------+  |

&#x20; |    \* dbserver.cfg     | ------------> |  | Agent + Plugins |  |

&#x20; |    \* webserver.cfg    |               |  +-----------------+  |

&#x20; |                       |               +-----------------------+

&#x20; |  - Commands List:     |

&#x20; |    \* check\_ncpa       |               +-----------------------+

&#x20; |    \* check\_nrpe       |  Queries /    |      WEB SERVER       |

&#x20; |                       |  Polls        |  +-----------------+  |

&#x20; |                       | ------------> |  | Agent + Plugins |  |

&#x20; +-----------------------+               |  +-----------------+  |

&#x20;                                         +-----------------------+







Nagios server --- **pull time collects info** 
agent -- **push time   pushes info to server**






=======================================================================

NETWORK \& SERVER MONITORING SOFTWARE (NAGIOS \& PROMETHEUS,)

========================================================================







\## 1. Overview of Network Monitoring Tools

\-> Purpose : Monitors uptime, performance, resource usage, and health of network devices (routers, switches, firewalls) and servers (web servers, database servers).

\-> Popular Tools:

&#x20;  -> \*\*Prometheus\*\* : Open-source, pull-based time-series metrics monitoring system (commonly paired with Grafana for dashboards and Node Exporter for server metrics).

&#x20;  -> \*\*Nagios\*\*     : Industry-standard infrastructure \& network monitoring platform available in two editions:

&#x20;     -> \*\*Nagios Core (Community)\*\* : Free, open-source monitoring engine with CLI/config-file management and a web status interface.

&#x20;     -> \*\*Nagios XI (Paid / Enterprise)\*\* : Commercial version built on Nagios Core featuring an advanced web GUI, automated configuration wizards, graphs, and reporting.



\## 2. Nagios Architecture (Server vs. Monitored Target Agents)



\### A. Nagios Server (Central Monitoring Host)

\-> Maintains an inventory list of all monitored target hosts (e.g., DB servers, Web servers, Routers, Switches).

\-> Defines monitoring checks using its own \*\*Commands list\*\* (`commands.cfg`), specifying which plugin/command to run against each target server.

\-> Uses a \*\*dedicated configuration file per monitored server\*\* (e.g., `webserver1.cfg`, `dbserver1.cfg`) defining the host IP, check intervals, contact alerts, and assigned services.



\### B. Monitoring Agents Installed on Target Servers (DB Servers / Web Servers)

\-> To inspect internal OS metrics (not visible externally over the network), an agent is installed on each target server:

&#x20;  -> \*\*NCPA (Nagios Cross-Platform Agent)\*\* : Modern, unified cross-platform agent (Linux/Windows/macOS) queried by Nagios Server using the `check\_ncpa.py` plugin over HTTPS (port 5693).

&#x20;  -> \*\*NRPE (Nagios Remote Plugin Executor)\*\* : Classic Linux/Unix agent queried by Nagios Server using the `check\_nrpe` plugin (port 5666) to execute local check scripts.



\### C. Common Resource \& Service Checks Executed via Agents

\-> `check\_ncpa`  : Master plugin on the Nagios Server that communicates with the NCPA agent on the target host to run specific metric checks.

\-> `check\_cpu`   : Monitors CPU utilization / processor load percentage on the target server.

\-> `check\_memory`: Monitors RAM and swap memory usage on the target server.

\-> `check\_disk`  : Monitors filesystem / partition disk space usage and alerts before storage fills up.



































**## 4.  Nagios Core Installation on CentOS / RHEL Server                                       SNMP Integration possible with NAGIOS**



\### SNMP Protocol Support

\-> \*\*SNMP (Simple Network Management Protocol)\*\* can also be used with Nagios (via `check\_snmp` and `net-snmp` utilities) to monitor routers, switches, firewalls, printers, and servers without installing a custom agent.



\### Step 1: Disable SELinux (Runtime + Permanent) on `nagioserver`

\-> Put SELinux into Permissive mode immediately without rebooting:

&#x20;  -> sudo setenforce 0

\-> Make SELinux disabled permanently across reboots (`sudo vim /etc/selinux/config`):

&#x20;  -> Note: Do not just comment out `#SELINUX=enforcing`—explicitly add/set:

&#x20;     SELINUX=disabled

&#x20;  -> Save and exit (`:wq`)



\### Step 2: Install Required Build Tools, Web Server (Apache/PHP) \& SNMP Packages

\-> Run on `nagioserver`:

&#x20;  -> sudo yum install -y gcc glibc glibc-common wget unzip httpd php php-cli gd gd-devel openssl-devel net-snmp perl















\### Step 3: Install Build Utilities \& Download Nagios Core Source (`4.5.14`)

\-> Install additional build and SNMP utilities:

&#x20;  -> sudo yum install -y make gettext autoconf net-snmp-utils epel-release automake

\-> Navigate to `/tmp/`, download the Nagios Core archive, extract it, and enter the directory:

&#x20;  -> cd /tmp/

&#x20;  -> wget -O nagioscore.tar.gz https://assets.nagios.com/downloads/nagioscore/releases/nagios-4.5.14.tar.gz

&#x20;  -> tar xzf nagioscore.tar.gz

&#x20;  -> cd nagios-4.5.14/



\### Step 4: Compile \& Install Nagios Core Binaries, Users, Configs \& Web Interface

\-> Run the configure script and compile Nagios Core:

&#x20;  -> sudo ./configure

&#x20;  -> sudo make all

\-> Create the `nagios` user/group and add the Apache web server user (`apache`) to the `nagios` group:

&#x20;  -> sudo make install-groups-users

&#x20;  -> sudo usermod -a -G nagios apache

\-> Install the main Nagios binaries, CGIs, and HTML web files:

&#x20;  -> sudo make install

\-> Configure permissions on the external command directory (`/usr/local/nagios/var/rw`):

&#x20;  -> sudo make install-commandmode

\-> Install sample configuration files (`/usr/local/nagios/etc/`):

&#x20;  -> sudo make install-config

\-> Install the Apache web server configuration file (`/etc/httpd/conf.d/nagios.conf`):

&#x20;  -> sudo make install-webconf

\-> Install and register the `systemd` service daemon (`nagios.service`):

&#x20;  -> sudo make install-daemoninit













\### Step 5: Configure Web Authentication (`nagiosadmin`), Firewall \& Start Services

\-> Create the Nagios WebGUI administrator account (`nagiosadmin`) and set a password:

&#x20;  -> sudo htpasswd -c /usr/local/nagios/etc/htpasswd.users nagiosadmin

\-> Open HTTP port `80/tcp` in `firewalld` (runtime + permanent):

&#x20;  -> sudo firewall-cmd --zone=public --add-port=80/tcp

&#x20;  -> sudo firewall-cmd --zone=public --add-port=80/tcp --permanent

\-> Enable and start both Apache (`httpd`) and Nagios (`nagios`) services:

&#x20;  -> sudo systemctl enable --now httpd

&#x20;  -> sudo systemctl enable --now nagios

\-> Verify WebGUI Access:

&#x20;  -> Open a browser and navigate to: http://<nagioserver-IP>/nagios

&#x20;  -> Sign in with username `nagiosadmin` and the password set above.









\### Step 6: Install SNMP Perl Dependencies \& Download Nagios Plugins (`2.2.1`)

\-> Install required build, SSL, and SNMP Perl packages:

&#x20;  -> sudo yum install -y make gettext automake autoconf wget openssl-devel net-snmp net-snmp-utils epel-release

&#x20;  -> sudo yum install -y perl-Net-SNMP

\-> Navigate to `/tmp/`, download the Nagios Plugins archive, and extract it:

&#x20;  -> cd /tmp/

&#x20;  -> sudo wget --no-check-certificate -O nagios-plugins.tar.gz https://github.com/nagios-plugins/nagios-plugins/archive/release-2.2.1.tar.gz

&#x20;  -> tar zxf nagios-plugins.tar.gz

&#x20;  -> cd nagios-plugins-release-2.2.1/



### Step 7: Compile \& Install Nagios Plugins + `check\_nrpe` Plugin (All in `sudo` Mode)

\-> Ensure you are inside `/tmp/nagios-plugins-release-2.2.1/`:

&#x20;  -> sudo ./tools/setup

&#x20;  -> sudo ./configure

&#x20;  -> sudo make

&#x20;  -> sudo make install

\-> Install the NRPE plugin package from EPEL and copy `check\_nrpe` into Nagios Core's plugin directory (`/usr/local/nagios/libexec/`):

&#x20;  -> sudo yum install -y nagios-plugins-nrpe

&#x20;  -> sudo cp /usr/lib64/nagios/plugins/check\_nrpe /usr/local/nagios/libexec/

\-> Verify plugins are installed and start/restart the Nagios service:

&#x20;  -> ls /usr/local/nagios/libexec/

&#x20;  -> sudo systemctl restart nagios

&#x20;  -> sudo systemctl status nagios











### Step 9: Define `check\_ncpa` Command \& Enable `servers/` Host Directory



\#### 1. Add `check\_ncpa` Command Definition (`sudo vim /usr/local/nagios/etc/objects/commands.cfg`)

\-> Add the following command block to `commands.cfg` so Nagios services can call `check\_ncpa.py`:

&#x20;  define command {

&#x20;      command\_name    check\_ncpa

&#x20;      command\_line    $USER1$/check\_ncpa.py -H $HOSTADDRESS$ $ARG1$

&#x20;  }

\-> \*(Note: Ensure the closing curly brace `}` is present at the end of the `define command {` block before saving!)\*



\#### 2. Enable `cfg\_dir=/usr/local/nagios/etc/servers` in `nagios.cfg` (`sudo vim /usr/local/nagios/etc/nagios.cfg`)

\-> Uncomment (or add around line 51) the directory directive so Nagios automatically loads all per-server `.cfg` files inside `servers/`:

&#x20;  cfg\_dir=/usr/local/nagios/etc/servers

\-> Save and exit (`:wq`)



\#### 3. Create the `servers` Directory on `nagioserver`

\-> Run:

&#x20;  sudo mkdir -p /usr/local/nagios/etc/servers



\#### 4. Quick RHEL/CentOS 9 Compatibility Check for `check\_ncpa.py`

\-> On RHEL/CentOS 9, `/usr/bin/python` may not exist by default (only `python3`). Verify with:

&#x20;  head -n 1 /usr/local/nagios/libexec/check\_ncpa.py

\-> If it points to `#!/usr/bin/env python` and `python` is missing, either link Python 3 or update the shebang:

&#x20;  sudo ln -s /usr/bin/python3 /usr/bin/python













\### Step 10: Create Per-Server Monitoring File (`client2.cfg`) \& Start Nagios Service



\#### 1. Create Host \& Service Definitions (`sudo vim /usr/local/nagios/etc/servers/client2.cfg`)

\-> Add the `host` block and `service` check blocks (using `check\_ncpa` on port `5693` with token `ditissdemo25`):



&#x20;  define host {

&#x20;      use             linux-server

&#x20;      host\_name       client2

&#x20;      alias           client2

&#x20;      address         192.168.74.224

&#x20;  }



&#x20;  define service {

&#x20;      host\_name               client2

&#x20;      service\_description     CPU Usage

&#x20;      check\_command           check\_ncpa!-t 'ditissdemo25' -P 5693 -M cpu/percent -w 20 -c 40 -q 'aggregate=avg'

&#x20;      max\_check\_attempts      5

&#x20;      check\_interval          5

&#x20;      retry\_interval          1

&#x20;      check\_period            24x7

&#x20;      notification\_interval   60

&#x20;      notification\_period     24x7

&#x20;      contacts                nagiosadmin

&#x20;      register                1

&#x20;  }



\-> \*(Note: Ensure `host\_name` in every `define service` block matches `host\_name` in `define host`—e.g., `client2` as shown in your screenshot!)\*



\#### 2. Verify Nagios Configuration Syntax (Pre-Flight Check)

\-> Run:

&#x20;  sudo /usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg

\-> Expected Output:

&#x20;  Total Warnings: 0

&#x20;  Total Errors:   0

&#x20;  Things look okay - No serious problems were detected during the pre-flight check



\#### 3. Start, Enable \& Verify the Nagios Core Daemon (`nagios.service`)

\-> Run:

&#x20;  sudo systemctl start nagios

&#x20;  sudo systemctl enable nagios

&#x20;  sudo systemctl status nagios

\-> Confirm `Active: active (running)`










## 5. Client-Side NCPA Agent Installation \& Configuration (On Target Server: `client2`)



\### Step 1: Install Nagios Repository \& NCPA Agent Package (`client2`)

\-> Add the official Nagios EL9 repository RPM:

&#x20;  -> sudo rpm -Uvh https://repo.nagios.com/nagios/9/nagios-repo-9-2.el9.noarch.rpm

\-> Install the NCPA agent package:

&#x20;  -> sudo yum install -y ncpa



\### Step 2: Configure API Token (`community\_string`) in `/usr/local/ncpa/etc/ncpa.cfg`

\-> Edit the NCPA configuration file on `client2`:

&#x20;  -> sudo vim /usr/local/ncpa/etc/ncpa.cfg

\-> Under the `\[api]` section, change `community\_string = mytoken` to match the token configured on `nagioserver`:

&#x20;  -> community\_string = ditissdemo25

\-> Save and exit (`:wq`)



\### Step 3: Open Firewall Ports (`5693/tcp`, `80/tcp`) \& Start/Enable NCPA Service (`client2`)

\-> Allow NCPA listener port `5693/tcp` and HTTP port `80/tcp` in `firewalld`:

&#x20;  -> sudo firewall-cmd --add-port=5693/tcp --permanent

&#x20;  -> sudo firewall-cmd --add-port=80/tcp --permanent

&#x20;  -> sudo firewall-cmd --reload

\-> Start, enable, and verify `ncpa.service`:

&#x20;  -> sudo systemctl enable --now ncpa

&#x20;  -> sudo systemctl status ncpa



\### Step 4: Verify NCPA Web GUI \& Test Live API Query from `nagioserver`

\-> Verify NCPA Web GUI in Browser:

&#x20;  -> Open https://192.168.74.224:5693/gui/ -> bypass self-signed certificate warning -> log in with token `ditissdemo25` to view live stats, API browser, and top processes.

\-> Test live NCPA check from `nagioserver` CLI:

&#x20;  -> /usr/local/nagios/libexec/check\_ncpa.py -H 192.168.74.224 -t 'ditissdemo25' -P 5693 -M cpu/percent -w 20 -c 40 -q 'aggregate=avg'

\-> Expected Output:

&#x20;  -> OK: Percent was 1.00 % | 'percent'=1.00%;20;40;



\### Step 5: Add Memory, Disk \& HTTP Service Checks to `/usr/local/nagios/etc/servers/client2.cfg` (`nagioserver`)

\-> Edit `client2.cfg` on `nagioserver` (`sudo vim /usr/local/nagios/etc/servers/client2.cfg`) and append:



&#x20;  define service {

&#x20;      host\_name               client2

&#x20;      service\_description     Memory Usage

&#x20;      check\_command           check\_ncpa!-t 'ditissdemo25' -P 5693 -M memory/virtual -w 50 -c 80 -u G

&#x20;      max\_check\_attempts      5

&#x20;      check\_interval          5

&#x20;      retry\_interval          1

&#x20;      check\_period            24x7

&#x20;      notification\_interval   60

&#x20;      notification\_period     24x7

&#x20;      contacts                nagiosadmin

&#x20;      register                1

&#x20;  }



&#x20;  define service {

&#x20;      host\_name               client2

&#x20;      service\_description     Disk Usage (Root /)

&#x20;      check\_command           check\_ncpa!-t 'ditissdemo25' -P 5693 -M 'disk/logical/|' -w 70 -c 90 -u G

&#x20;      max\_check\_attempts      5

&#x20;      check\_interval          5

&#x20;      retry\_interval          1

&#x20;      check\_period            24x7

&#x20;      notification\_interval   60

&#x20;      notification\_period     24x7

&#x20;      contacts                nagiosadmin

&#x20;      register                1

&#x20;  }



&#x20;  define service {

&#x20;      host\_name               client2

&#x20;      service\_description     HTTP Web Server

&#x20;      check\_command           check\_http

&#x20;      max\_check\_attempts      5

&#x20;      check\_interval          5

&#x20;      retry\_interval          1

&#x20;      check\_period            24x7

&#x20;      notification\_interval   60

&#x20;      notification\_period     24x7

&#x20;      contacts                nagiosadmin

&#x20;      register                1

&#x20;  }



\-> Validate configuration and restart Nagios on `nagioserver`:

&#x20;  -> sudo /usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg

&#x20;  -> sudo systemctl restart nagios

\-> Verify in Nagios WebGUI:

&#x20;  -> Open http://<nagioserver-IP>/nagios -> click 'Services' in the left sidebar to confirm `CPU Usage`, `Memory Usage`, `Disk Usage (Root /)`, and `HTTP Web Server` report `OK`.



