# Installing and Configuring Snort 2.9 on Linux

This guide covers installing **Snort 2.9.20**, configuring a basic home
network, testing an ICMP alert rule, and running Snort with `systemd`.

## 1. Install the required packages

Enable EPEL and the CodeReady Builder (CRB) repository where applicable.

``` bash
sudo dnf install -y epel-release

sudo dnf config-manager --set-enabled crb

sudo dnf update -y
```

Install the build tools and libraries:

``` bash
sudo dnf install -y \
  gcc gcc-c++ libnetfilter_queue-devel git flex bison \
  zlib zlib-devel pcre pcre-devel libdnet libdnet-devel \
  libnghttp2 wget xz-devel
```

> Repository names and package availability vary by distribution and
> version. On some systems, `config-manager` is provided by
> `dnf-plugins-core`; install that package if the command is
> unavailable.

## 2. Download and install Snort

Move to your home directory and download the RPM:

``` bash
cd ~
wget https://www.snort.org/downloads/snort/snort-2.9.20-1.f35.x86_64.rpm
```

Install it:

``` bash
sudo dnf install -y ./snort-2.9.20-1.f35.x86_64.rpm
```

If your system only provides `yum`, use the equivalent local-install
command:

``` bash
sudo yum localinstall -y ./snort-2.9.20-1.f35.x86_64.rpm
```

If the library symlink is needed because of a library-name mismatch,
first verify the actual installed library:

``` bash
ls -l /usr/lib64/libdnet.so*
```

Only if `/usr/lib64/libdnet.so.1.0.1` exists and the expected link is
missing, create it:

``` bash
sudo ln -s /usr/lib64/libdnet.so.1.0.1 /usr/lib64/libdnet.1
```

Check the installation:

``` bash
sudo snort -V
```

## 3. Configure Snort

Open the configuration file:

``` bash
sudo vi /etc/snort/snort.conf
```

### Configure your home network

Replace `192.168.1.0/24` with your actual LAN network in CIDR notation.
For example, if your LAN devices use addresses from `192.168.1.1`
through `192.168.1.254`, the network is commonly `192.168.1.0/24`.

``` conf
ipvar HOME_NET 192.168.1.0/24
ipvar EXTERNAL_NET !$HOME_NET
```

### Configure rule paths

Ensure the following paths are set:

``` conf
var RULE_PATH /etc/snort/rules
var SO_RULE_PATH /etc/snort/so_rules
var PREPROC_RULE_PATH /etc/snort/preproc_rules

var WHITE_LIST_PATH /etc/snort/rules
var BLACK_LIST_PATH /etc/snort/rules
```

### Configure unified2 logging

Find the output configuration section and enable unified2 output:

``` conf
output unified2: filename snort.log, limit 128
```

Make sure this output line is not commented out. Avoid enabling
duplicate output directives unintentionally.

### Include your local rules

Add the following line at the end of the configuration file:

``` conf
include $RULE_PATH/local.rules
```

Save and close the file.

## 4. Create the required rule files and directory

Create the whitelist, blacklist, and local rule files:

``` bash
sudo touch /etc/snort/rules/white_list.rules
sudo touch /etc/snort/rules/black_list.rules
sudo touch /etc/snort/rules/local.rules
```

Create the dynamic rules directory and assign ownership:

``` bash
sudo mkdir -p /usr/local/lib/snort_dynamicrules
sudo chown -R snort:snort /usr/local/lib/snort_dynamicrules
```

If your installation uses a different Snort user or group, adjust the
ownership accordingly. Also ensure that the Snort process can read its
configuration and rule files and write to its log directory.

## 5. Validate the configuration

Run Snort's configuration test:

``` bash
sudo snort -T -c /etc/snort/snort.conf
```

A successful test should end with a message similar to:

``` text
Snort successfully validated the configuration!
```

Resolve any reported errors before starting Snort.

## 6. Add a local ICMP alert rule

Open the local rules file:

``` bash
sudo vi /etc/snort/rules/local.rules
```

Add this rule:

``` snort
alert icmp $HOME_NET any -> $EXTERNAL_NET any (msg:"Ping from LAN"; sid:1000001; rev:1;)
```

This rule generates an alert for ICMP traffic travelling from the
configured home network to addresses outside that network.

Save the file, then validate the configuration again:

``` bash
sudo snort -T -c /etc/snort/snort.conf
```

## 7. Test Snort manually

First, identify the network interface connected to your LAN:

``` bash
ip -br address
```

The example below uses `ens160`. Replace it with your actual interface
name.

Start Snort in the foreground:

``` bash
sudo snort -A console -i ens160 -c /etc/snort/snort.conf -q
```

Snort should now monitor traffic on that interface.

Open a second terminal and generate ICMP traffic:

``` bash
ping 8.8.8.8
```

Stop the ping after a few packets with `Ctrl+C`. Check the Snort
terminal for an alert similar to:

``` text
Ping from LAN
```

Stop Snort with `Ctrl+C`.

> **Troubleshooting:** If no alert appears, confirm that the interface
> is correct, the host's source IP belongs to `HOME_NET`, the
> destination is outside `HOME_NET`, and the traffic is visible on the
> monitored interface. You can inspect interfaces and addresses with
> `ip -br address`.

## 8. Run Snort as a systemd service

Create a systemd unit:

``` bash
sudo vi /etc/systemd/system/snort.service
```

Add the following configuration, replacing `ens160` with your interface:

``` ini
[Unit]
Description=Snort 2.9 IDS/IPS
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

> The command above runs Snort in the foreground, which is appropriate
> for `Type=simple`. Do not add Snort's `-D` daemon option to this unit;
> systemd should supervise the foreground process.

Reload systemd and start Snort:

``` bash
sudo systemctl daemon-reload
sudo systemctl start snort
```

Check the service status:

``` bash
sudo systemctl status snort
```

If the service starts successfully, enable it at boot:

``` bash
sudo systemctl enable snort
```

Useful service commands:

``` bash
# Stop Snort
sudo systemctl stop snort

# Restart Snort
sudo systemctl restart snort

# View recent service logs
sudo journalctl -u snort -n 50 --no-pager

# Follow service logs
sudo journalctl -u snort -f
```

## 9. SELinux considerations

Do **not** disable SELinux as a first troubleshooting step. Check
whether SELinux is enforcing:

``` bash
getenforce
```

-   This guide configures alerting/monitoring. It does not configure
    inline IPS packet blocking.
-   Use this setup only on systems and networks you own or are
    authorized to monitor.
