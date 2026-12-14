# Nginx Reverse Proxy Lab Guide (Rocky Linux)

## 1. Lab Architecture & Required Machines

This lab requires **3 virtual machines** (all minimal Rocky Linux installs with network adapters set to **NAT mode**) plus your **Windows host machine** acting as the browser client.

| Machine | Role | Software | Purpose |
| :--- | :--- | :--- | :--- |
| **VM 1** | Backend Web Server 1 (`client1`) | Apache (`httpd`) | Serves content when accessing `http://<VM3_IP>/` (or `/client1`) |# Nginx Lab Guide: Reverse Proxy and Load Balancing (Rocky Linux)

## Lab Setup

3 minimal Rocky Linux VMs (**NAT mode**) and a Windows host as the client.

| Machine | Role | Software |
| :--- | :--- | :--- |
| VM 1 | Backend server 1 | `httpd` |
| VM 2 | Backend server 2 | `httpd` |
| VM 3 | Nginx proxy | `nginx` |
| Windows | Tester | Browser / PowerShell |

---

## Common Preparation

### All 3 VMs

```bash
sudo setenforce 0
sudo sed -i 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config
sudo systemctl enable --now firewalld
sudo firewall-cmd --add-service=http --permanent
sudo firewall-cmd --reload
ip -br addr
```

### VM 1

```bash
sudo dnf install -y httpd
echo "<h1>Backend Apache Server 1 - $(hostname -I | awk '{print $1}')</h1>" | sudo tee /var/www/html/index.html
sudo systemctl enable --now httpd
```

### VM 2

```bash
sudo dnf install -y httpd
echo "<h1>Backend Apache Server 2 - $(hostname -I | awk '{print $1}')</h1>" | sudo tee /var/www/html/index.html
sudo systemctl enable --now httpd
```

### VM 3

```bash
sudo dnf install -y nginx
sudo cp /etc/nginx/nginx.conf ~/nginx.conf
sudo systemctl enable --now nginx
```

Open `/etc/nginx/nginx.conf` with `sudo vi`, and replace the default `server { ... }` block with the one from **Scenario 1** or **Scenario 2**. Keep it inside `http { }`.

---

## Scenario 1: Path-Based Reverse Proxy

Each path goes to one specific server.

```nginx
    server {
        listen       80;
        include /etc/nginx/default.d/*.conf;

        location /client1/ {
            proxy_pass http://<VM1_IP>:80/;
        }

        location /client2/ {
            proxy_pass http://<VM2_IP>:80/;
        }
    }
```

### Apply and Test

```bash
sudo nginx -t && sudo systemctl restart nginx
```

| URL | Result |
| :--- | :--- |
| `http://<VM3_IP>/client1/` | Backend Apache Server 1 |
| `http://<VM3_IP>/client2/` | Backend Apache Server 2 |

---

## Scenario 2: Load Balancing with Upstream

One path is shared between both servers.

```nginx
    upstream backend {
        zone backend 64k;
        server <VM1_IP>:80;
        server <VM2_IP>:80;
    }

    server {
        listen       80;
        include /etc/nginx/default.d/*.conf;

        location / {
            proxy_pass http://backend;
        }
    }
```

`zone` makes all Nginx worker processes share the group's state.

### Apply and Test

```bash
sudo nginx -t && sudo systemctl restart nginx
```

From Windows PowerShell:

```powershell
1..6 | ForEach-Object { curl.exe -s http://<VM3_IP>/ }
```

With Round Robin, the two servers take turns.

### Algorithms

Add **one** of these lines inside the `upstream` block, then apply again.

| Method | Line to add | Behaviour |
| :--- | :--- | :--- |
| Round Robin | none (default) | Servers take turns |
| Least Connections | `least_conn;` | Fewest active connections wins |
| IP Hash | `ip_hash;` | Same client, same server |
| Generic Hash | `hash $request_uri consistent;` | Same URI, same server |
| Random | `random two least_conn;` | Picks two at random, uses the less busy one |

### Server Options

| Option | Example | Effect |
| :--- | :--- | :--- |
| Weight | `server <VM1_IP>:80 weight=5;` | Gets 5 of every 6 requests |
| Backup | `server <VM2_IP>:80 backup;` | Used only if the primary is unavailable |
| Down | `server <VM2_IP>:80 down;` | Removed from rotation |

`backup` does not work with `ip_hash`, `hash` or `random`. `slow_start` and `least_time` need NGINX Plus.

### Failover Test

On VM 1, run `sudo systemctl stop httpd`, then repeat the PowerShell test. All responses should come from VM 2. Restore with `sudo systemctl start httpd`.
| **VM 2** | Backend Web Server 2 (`client2`) | Apache (`httpd`) | Serves content when accessing `http://<VM3_IP>/courses` (or `/client2`) |
| **VM 3** | Main Reverse Proxy Server | Nginx (`nginx`) | Receives requests from Windows and proxies them to VM 1 or VM 2 |
| **Windows Host** | Client / Tester | Web Browser | Connects to `VM 3` to verify reverse proxy routing |

---

## 2. Base Preparation (Run on All 3 VMs)

Set SELinux to permissive mode, enable the HTTP firewall rule, and check each VM's assigned NAT IP address on **VM 1, VM 2, and VM 3**:

```bash
sudo setenforce 0
sudo sed -i 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config
sudo systemctl enable --now firewalld
sudo firewall-cmd --add-service=http --permanent
sudo firewall-cmd --reload
ip -br addr
```

---

## 3. Configure Backend Web Servers (VM 1 & VM 2)

### VM 1 (Apache Backend 1)

Install Apache, create an `index.html` containing VM 1's IP address, and start the service:

```bash
sudo dnf install -y httpd
echo "<h1>Backend Apache Server 1 - $(hostname -I | awk '{print $1}')</h1>" | sudo tee /var/www/html/index.html
sudo systemctl enable --now httpd
```

### VM 2 (Apache Backend 2)

Install Apache, create an `index.html` containing VM 2's IP address, and start the service:

```bash
sudo dnf install -y httpd
echo "<h1>Backend Apache Server 2 - $(hostname -I | awk '{print $1}')</h1>" | sudo tee /var/www/html/index.html
sudo systemctl enable --now httpd
```

---

## 4. Install Nginx on Main Machine (VM 3)

Install Nginx, create a backup of the original `nginx.conf` in your home directory, and start Nginx:

```bash
sudo dnf install -y nginx
sudo cp /etc/nginx/nginx.conf ~/nginx.conf
sudo systemctl enable --now nginx
```

Verify initial setup by opening `http://<VM3_IP>` in your Windows browser—you should see the default Nginx welcome page.

---

## 5. Configure Nginx as a Reverse Proxy (`/etc/nginx/nginx.conf` on VM 3)

Open `/etc/nginx/nginx.conf` on **VM 3**:

```bash
sudo vi /etc/nginx/nginx.conf
```

Locate the `server { ... }` block (around lines 38–45), comment out these three lines:
- `# listen       [::]:80;`
- `# server_name  _;`
- `# root         /usr/share/nginx/html;`

Then add your `location` blocks right after `include /etc/nginx/default.d/*.conf;` (replacing `<VM1_IP>` and `<VM2_IP>` with your actual backend IP addresses):

```nginx
    server {
        listen       80;
        # listen       [::]:80;
        # server_name  _;
        # root         /usr/share/nginx/html;

        # Load configuration files for the default server block.
        include /etc/nginx/default.d/*.conf;

        location / {
            proxy_pass http://<VM1_IP>/;
            proxy_buffering off;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-Host $host;
            proxy_set_header X-Forwarded-Port $server_port;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
        }

        location /courses {
            proxy_pass http://<VM2_IP>/;
            proxy_buffering off;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-Host $host;
            proxy_set_header X-Forwarded-Port $server_port;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
        }
    }
```

> **Note for `/client1` and `/client2` paths:** If you want to route using `/client1` and `/client2` instead of `/` and `/courses`, change `location /` to `location /client1` and `location /courses` to `location /client2`, keeping the trailing `/` on `proxy_pass http://<VM1_IP>/;` and `proxy_pass http://<VM2_IP>/;`.

---

## 6. Test Syntax, Restart Nginx, and Verify

1. **Validate and restart Nginx on VM 3:**

```bash
sudo nginx -t
sudo systemctl restart nginx
```

2. **Test from your Windows browser:**
   - Visit `http://<VM3_IP>` (or `http://<VM3_IP>/client1`) $\rightarrow$ Displays **Backend Apache Server 1 (`<VM1_IP>`)**.
   - Visit `http://<VM3_IP>/courses` (or `http://<VM3_IP>/client2`) $\rightarrow$ Displays **Backend Apache Server 2 (`<VM2_IP>`)**.
