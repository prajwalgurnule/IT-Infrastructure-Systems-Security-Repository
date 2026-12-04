#!/bin/bash


shopt -u patsub_replacement 2>/dev/null

read -rp "Domain (bina www, e.g. boomshakalaka.in): " D
D="${D,,}"; D="${D#www.}"
[ -z "$D" ] && { echo "Domain zaroori hai."; exit 1; }

read -rp "Server IP [$(hostname -I 2>/dev/null | awk '{print $1}')]: " IP
[ -z "$IP" ] && IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
[[ "$IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || { echo "IP sahi format mein dalo (e.g. 192.168.1.11)."; exit 1; }

read -rp "Ubuntu user [$USER]: " U
[ -z "$U" ] && U="$USER"

read -rp "Root CA naam [rootCA11]: " R
[ -z "$R" ] && R="rootCA11"
read -rp "Sub CA naam [subCA11]: " S
[ -z "$S" ] && S="subCA11"

echo "Website ka HTML content likho (multi-line ho sakta hai). Khatam karne ke liye khali line dabao."
echo "Khali chhodo to default heading lagegi."
HTML=""
while IFS= read -r line; do
  [ -z "$line" ] && break
  HTML+="$line"$'\n'
done
HTML="${HTML%$'\n'}"
[ -z "$HTML" ] && HTML="<h1>Welcome to $D</h1>"

W="www.$D"
B="${D%%.*}"
OUT="pki_https_commands_${B}.txt"

read -r -d '' T <<'TPL'
PRIVATE PKI + HTTPS WEBSITE (OpenSSL, BIND9, Apache)
====================================================
Chain of trust:
  @@R@@ (self-signed, trusted by Windows)
    └── @@S@@ (signed by root)
          └── @@W@@ (signed by Sub CA, used by Apache)

Values:
  Ubuntu user : @@U@@
  Server IP   : @@IP@@
  Domain      : @@W@@
  Work folder : ~/pKI

Steps order mein karo. Har step ke baad Check command chalao.


STEP 1: Folder structure
------------------------
mkdir -p ~/pKI/{rootca,subca,web}
for d in rootca subca web; do mkdir -p ~/pKI/$d/{certs,csr,private}; done
ls ~/pKI/*

Check: teeno folders mein certs csr private dikhne chahiye.


STEP 2: Root CA
---------------
cd ~/pKI/rootca
openssl genrsa -out private/@@R@@.key 2048
openssl req -x509 -new -nodes -key private/@@R@@.key -sha256 -days 3650 -out certs/@@R@@.crt

Prompts:
  Country Name:        IN
  State:               MH
  Locality:            Pune
  Organization:        CDAC
  Organizational Unit: ACTS
  Common Name:         @@R@@
  Email:               <your email>

Check:
ls certs/ private/
openssl x509 -in certs/@@R@@.crt -noout -subject -dates


STEP 3: Sub CA
--------------
3a. Key aur CSR (Common Name: @@S@@)
cd ~/pKI/subca
openssl genrsa -out private/@@S@@.key 2048
openssl req -new -key private/@@S@@.key -out csr/@@S@@.csr

3b. Extension file
cat > subca_ext.cnf << 'EOF'
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EOF
ls

3c. Root se sign karo
openssl x509 -req -in csr/@@S@@.csr \
  -CA ../rootca/certs/@@R@@.crt -CAkey ../rootca/private/@@R@@.key \
  -CAcreateserial -out certs/@@S@@.crt -days 1825 -sha256 -extfile subca_ext.cnf

Check: "Certificate request self-signature ok" aana chahiye aur ls certs/ mein @@S@@.crt dikhe.


STEP 4: Website certificate
---------------------------
4a. Key aur CSR (Common Name: @@W@@)
cd ~/pKI/web
openssl genrsa -out private/@@B@@.key 2048
openssl req -new -key private/@@B@@.key -out csr/@@B@@.csr

4b. Extension file (SAN ke saath)
cat > server_ext.cnf << 'EOF'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,nonRepudiation,keyEncipherment,keyAgreement
extendedKeyUsage=serverAuth,clientAuth,emailProtection
subjectAltName=@alt_names

[alt_names]
DNS.1=@@W@@
DNS.2=@@D@@
EOF

4c. Sub CA se sign karo
openssl x509 -req -in csr/@@B@@.csr \
  -CA ../subca/certs/@@S@@.crt -CAkey ../subca/private/@@S@@.key \
  -CAcreateserial -out certs/@@B@@.crt -days 365 -sha256 -extfile server_ext.cnf

4d. Full chain (order: site, sub CA, root)
cat certs/@@B@@.crt ../subca/certs/@@S@@.crt ../rootca/certs/@@R@@.crt > certs/fullchain.crt

Check:
ls certs/
openssl verify -CAfile ../rootca/certs/@@R@@.crt -untrusted ../subca/certs/@@S@@.crt certs/@@B@@.crt
Expected: certs/@@B@@.crt: OK


STEP 5: DNS (BIND9)
-------------------
5a. Install
sudo apt update && sudo apt install -y bind9 dnsutils

5b. Zone declare karo
sudo nano /etc/bind/named.conf.local
Ye add karo:
zone "@@D@@" {
    type master;
    file "/etc/bind/db.@@B@@.local";
};

5c. Zone file
sudo cp /etc/bind/db.local /etc/bind/db.@@B@@.local
sudo tee /etc/bind/db.@@B@@.local > /dev/null << 'EOF'
$TTL    604800
@   IN  SOA @@D@@. root.@@D@@. (
            3        ; Serial
            604800   ; Refresh
            86400    ; Retry
            2419200  ; Expire
            604800 ) ; Negative Cache TTL
;
@    IN  NS   ns.@@D@@.
@    IN  A    @@IP@@
ns   IN  A    @@IP@@
www  IN  A    @@IP@@
EOF
(Zone file edit karo to Serial badhao.)

5d. Options file
sudo nano /etc/bind/named.conf.options
Content:
options {
        directory "/var/cache/bind";
        forwarders { 8.8.8.8; };
        dnssec-validation auto;
        listen-on-v6 { any; };
};
(nano: Ctrl+O, Enter = save, Ctrl+X = exit)

5e. Validate aur restart
sudo named-checkconf
sudo named-checkzone @@D@@ /etc/bind/db.@@B@@.local
sudo systemctl restart bind9
dig @127.0.0.1 @@W@@ +short
Expected: @@IP@@


STEP 6: Apache HTTPS
--------------------
6a. Install aur website content
sudo apt install -y apache2
sudo tee /var/www/html/index.html > /dev/null << 'EOF'
@@HTML@@
EOF

6b. Certificate files copy karo
mkdir -p ~/certs
cp ~/pKI/rootca/certs/@@R@@.crt ~/pKI/web/certs/fullchain.crt ~/pKI/web/private/@@B@@.key ~/certs/
ls -l ~/certs
Check: teen files dikhni chahiye.

6c. Virtual host
sudo tee /etc/apache2/sites-available/@@B@@-ssl.conf > /dev/null << 'EOF'
<VirtualHost *:443>
    ServerName @@W@@
    ServerAlias @@D@@
    DocumentRoot /var/www/html

    SSLEngine on
    SSLCertificateFile    /home/@@U@@/certs/fullchain.crt
    SSLCertificateKeyFile /home/@@U@@/certs/@@B@@.key
</VirtualHost>
EOF

6d. Enable aur restart
sudo a2enmod ssl
sudo a2ensite @@B@@-ssl
sudo apache2ctl configtest
sudo systemctl restart apache2
sudo systemctl status apache2 --no-pager
Expected: Syntax OK aur active (running).

6e. Agar Apache files read na kar paye, to /etc/ssl use karo
sudo mkdir -p /etc/ssl/@@B@@
sudo cp ~/certs/fullchain.crt ~/certs/@@B@@.key /etc/ssl/@@B@@/
sudo chmod 600 /etc/ssl/@@B@@/@@B@@.key
sudo sed -i 's#/home/@@U@@/certs/#/etc/ssl/@@B@@/#g' /etc/apache2/sites-available/@@B@@-ssl.conf
sudo apache2ctl configtest && sudo systemctl restart apache2

6f. Ubuntu par local test
curl -v --cacert ~/certs/@@R@@.crt --resolve @@W@@:443:127.0.0.1 https://@@W@@
Expected: "SSL certificate verify ok" aur aapka page.


STEP 7: Windows 11 client
-------------------------
7a. rootCA Windows par copy karo (WinSCP ya PowerShell)
WinSCP: SFTP, host @@IP@@, port 22, user @@U@@, file /home/@@U@@/certs/@@R@@.crt
PowerShell:
scp @@U@@_AT_@@IP@@:/home/@@U@@/certs/@@R@@.crt .

7b. Root ko trust karo
  1. Win+R, certmgr.msc
  2. Trusted Root Certification Authorities par right-click > All Tasks > Import
  3. @@R@@.crt select karo, store: Trusted Root Certification Authorities
  4. Security warning accept karo
(Kabhi .key file copy ya import mat karo.)

7c. Hosts file
Notepad ko Administrator se kholo > File > Open > C:\Windows\System32\drivers\etc\hosts
(filter: All Files). Last mein ye line add karke save karo:
@@IP@@   @@W@@

Check (Windows):
ping @@IP@@
ping @@W@@
Phir browser mein kholo: https://@@W@@
TPL

T="${T//@@HTML@@/$HTML}"
T="${T//@@IP@@/$IP}"
T="${T//@@U@@/$U}"
T="${T//@@R@@/$R}"
T="${T//@@S@@/$S}"
T="${T//@@W@@/$W}"
T="${T//@@B@@/$B}"
T="${T//@@D@@/$D}"
T="${T//_AT_/@}"

printf '%s\n' "$T" > "$OUT"
echo
echo "Ho gaya. File ban gayi: $(pwd)/$OUT"
