# Private PKI + HTTPS Website (OpenSSL / XCA, BIND9, Apache)

Is project mein hum apni **private Certificate Authority (CA)** banate hain, usse ek website ka certificate sign karte hain, aur Apache par HTTPS chalate hain. Windows client root CA ko trust karta hai, isliye browser mein **lock icon bina warning ke** dikhta hai.

## 1. Chain of trust

```
rootCA11   (self-signed, Windows isko trust karta hai)
   └── subCA11   (root ne sign kiya)
          └── www.<domain>   (subCA11 ne sign kiya, Apache use karta hai)
```

## 2. Apni values (yahan badlo)

| Item | Example | Tumhari value |
|---|---|---|
| Ubuntu user | `sarfaraz` | |
| Server IP | `192.168.1.11` | |
| Domain | `www.prn046.in` | |
| Work folder | `~/pKI` | |

Domain mein `<naam>` ka matlab domain ka pehla part hai (`prn046.in` ka `prn046`). Key aur cert files ke naam isi se bante hain.

**IP ke baare mein:** hamesha **real LAN IP** use karo (`hostname -I` ya `ip -br a` se `eth0`, `ens33`, `enp0s3`, `wlan0` wala). `br-...`, `docker0`, `virbr0` wale IP **galat** hain, Windows unhe reach nahi kar sakta. VM ho to network mode **Bridged** rakho.

## 3. Kya kya chahiye

- Ubuntu machine/VM (server)
- Windows 11 (client)
- `openssl`, `bind9`, `apache2` (Ubuntu), XCA (sirf XCA method ke liye, Windows par)

## 4. Do tareeke certificates banane ke

| | Method A: OpenSSL | Method B: XCA |
|---|---|---|
| Kahan | Sab Ubuntu terminal mein | Windows par GUI, phir files Ubuntu mein |
| Steps | Part 5 | Part 6 |
| Aage ka process | Part 7 se same | Part 7 se same |

Koi ek tareeka chuno. Dono ka result same hai.

---

## 5. Method A: OpenSSL (Ubuntu)

### Step 1: Folder structure
```bash
mkdir -p ~/pKI/{rootca,subca,web}
for d in rootca subca web; do mkdir -p ~/pKI/$d/{certs,csr,private}; done
ls ~/pKI/*
```

### Step 2: Root CA
```bash
cd ~/pKI/rootca
openssl genrsa -out private/rootCA11.key 2048
openssl req -x509 -new -nodes -key private/rootCA11.key -sha256 -days 3650 -out certs/rootCA11.crt
```
Prompts: Country `IN`, State `MH`, Locality `Pune`, Org `CDAC`, OU `ACTS`, **Common Name `rootCA11`**.

Check: `openssl x509 -in certs/rootCA11.crt -noout -subject -dates`

### Step 3: Sub CA
```bash
cd ~/pKI/subca
openssl genrsa -out private/subCA11.key 2048
openssl req -new -key private/subCA11.key -out csr/subCA11.csr    # Common Name: subCA11

cat > subca_ext.cnf << 'EOF'
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EOF

openssl x509 -req -in csr/subCA11.csr \
  -CA ../rootca/certs/rootCA11.crt -CAkey ../rootca/private/rootCA11.key \
  -CAcreateserial -out certs/subCA11.crt -days 1825 -sha256 -extfile subca_ext.cnf
```

### Step 4: Website certificate
```bash
cd ~/pKI/web
openssl genrsa -out private/<naam>.key 2048
openssl req -new -key private/<naam>.key -out csr/<naam>.csr      # Common Name: www.<domain>

cat > server_ext.cnf << 'EOF'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,nonRepudiation,keyEncipherment,keyAgreement
extendedKeyUsage=serverAuth,clientAuth,emailProtection
subjectAltName=@alt_names

[alt_names]
DNS.1=www.<domain>
DNS.2=<domain>
EOF

openssl x509 -req -in csr/<naam>.csr \
  -CA ../subca/certs/subCA11.crt -CAkey ../subca/private/subCA11.key \
  -CAcreateserial -out certs/<naam>.crt -days 365 -sha256 -extfile server_ext.cnf

cat certs/<naam>.crt ../subca/certs/subCA11.crt ../rootca/certs/rootCA11.crt > certs/fullchain.crt
```
Chain ka order: **site, sub CA, root**.

Check:
```bash
openssl verify -CAfile ../rootca/certs/rootCA11.crt -untrusted ../subca/certs/subCA11.crt certs/<naam>.crt
```
Expected: `certs/<naam>.crt: OK`

### Step 4e: Certs ko ek jagah copy karo
```bash
mkdir -p ~/certs
cp ~/pKI/rootca/certs/rootCA11.crt ~/pKI/web/certs/fullchain.crt ~/pKI/web/private/<naam>.key ~/certs/
```
Ab **Part 7** par jao.

---

## 6. Method B: XCA (Windows par certificates, Ubuntu par baaki)

### XCA mein banao
1. **File > New Database** (`pki.xdb`), password set karo.
2. **Root CA:** Certificates tab > New Certificate. Source: self-signed, SHA 256, template `[default] CA`, Apply all. Subject: Common Name `rootCA11`, naya RSA 2048 key. Extensions: type Certification Authority, 10 saal, Key usage `Certificate Sign` + `CRL Sign`.
3. **Sub CA:** New Certificate. Source: signing cert **rootCA11**, template `[default] CA`, Apply all. Subject: CN `subCA11`, naya key. Extensions: Certification Authority, path length `0`, 5 saal.
4. **Website:** New Certificate. Source: signing cert **subCA11**, template `[default] HTTPS_server`, Apply all. Subject: **CN `www.<domain>`**, naya key. Extensions: End Entity, 1 saal, **Subject alternative name** `DNS:www.<domain>, DNS:<domain>`, Key usage `Digital Signature` + `Key Encipherment`, Extended key usage `TLS Web Server Authentication`.

Browser SAN check karta hai, CN nahi. SAN na bhara to name-mismatch error aayega.

### Export karo (Certificates tab, format PEM)
| Kya | File |
|---|---|
| rootCA11 certificate | `rootCA11.crt` |
| subCA11 certificate | `subCA11.crt` |
| website certificate | `web.crt` |
| **website ki private key** (Private Keys tab, format PEM private, **encrypted ka tick hatao**) | `web.key` |

**Root aur Sub CA ki private keys Ubuntu mein mat le jao.** Wo XCA database mein Windows par hi rehni chahiye. Server par sirf website ki key jaati hai.

### Ubuntu mein chain banao
Files ko `~/certs/` mein copy karo (WinSCP, shared folder ya drag-drop), phir:
```bash
cd ~/certs
chmod 600 web.key
cat web.crt subCA11.crt rootCA11.crt > fullchain.crt

openssl verify -CAfile rootCA11.crt -untrusted subCA11.crt web.crt
openssl x509 -noout -modulus -in web.crt | md5sum
openssl rsa  -noout -modulus -in web.key | md5sum
```
Expected: `web.crt: OK`, aur dono `md5sum` **same**. Alag aayein to galat key export hui hai.

Is method mein key ka naam `web.key` hai, isliye Apache config mein `<naam>.key` ki jagah `web.key` likhna.

---

## 7. DNS (BIND9)

```bash
sudo apt update && sudo apt install -y bind9 dnsutils
sudo nano /etc/bind/named.conf.local
```
Add karo:
```
zone "<domain>" {
    type master;
    file "/etc/bind/db.<naam>.local";
};
```

Zone file banao (agar `db.local` na mile to `cp` skip karo, `tee` khud file banata hai):
```bash
sudo tee /etc/bind/db.<naam>.local > /dev/null << 'EOF'
$TTL    604800
@   IN  SOA <domain>. root.<domain>. (
            3        ; Serial
            604800   ; Refresh
            86400    ; Retry
            2419200  ; Expire
            604800 ) ; Negative Cache TTL
;
@    IN  NS   ns.<domain>.
@    IN  A    <IP>
ns   IN  A    <IP>
www  IN  A    <IP>
EOF
```
Zone file edit karo to **Serial** badhao.

Options file (`sudo nano /etc/bind/named.conf.options`):
```
options {
        directory "/var/cache/bind";
        forwarders { 8.8.8.8; };
        dnssec-validation auto;
        listen-on-v6 { any; };
};
```
nano mein save: `Ctrl+O`, `Enter`. Exit: `Ctrl+X`.

Validate:
```bash
sudo named-checkconf
sudo named-checkzone <domain> /etc/bind/db.<naam>.local
sudo systemctl restart bind9
dig @127.0.0.1 www.<domain> +short
```
Expected: `<IP>`

## 8. Apache HTTPS

```bash
sudo apt install -y apache2
sudo tee /var/www/html/index.html > /dev/null << 'EOF'
<h1>Welcome to www.<domain></h1>
EOF
```

Virtual host:
```bash
sudo tee /etc/apache2/sites-available/<naam>-ssl.conf > /dev/null << 'EOF'
<VirtualHost *:443>
    ServerName www.<domain>
    ServerAlias <domain>
    DocumentRoot /var/www/html

    SSLEngine on
    SSLCertificateFile    /home/<user>/certs/fullchain.crt
    SSLCertificateKeyFile /home/<user>/certs/<naam>.key
</VirtualHost>
EOF

sudo a2enmod ssl
sudo a2ensite <naam>-ssl
sudo apache2ctl configtest
sudo systemctl restart apache2
sudo systemctl status apache2 --no-pager
```
Expected: `Syntax OK` aur `active (running)`.

Agar Apache files read na kar paye, to `/etc/ssl` use karo:
```bash
sudo mkdir -p /etc/ssl/<naam>
sudo cp ~/certs/fullchain.crt ~/certs/<naam>.key /etc/ssl/<naam>/
sudo chmod 600 /etc/ssl/<naam>/<naam>.key
sudo sed -i 's#/home/<user>/certs/#/etc/ssl/<naam>/#g' /etc/apache2/sites-available/<naam>-ssl.conf
sudo apache2ctl configtest && sudo systemctl restart apache2
```

Ubuntu par local test:
```bash
curl -v --cacert ~/certs/rootCA11.crt --resolve www.<domain>:443:127.0.0.1 https://www.<domain>
```
Expected: `SSL certificate verify ok` aur welcome page.

## 9. Windows 11 client

1. **rootCA11.crt copy karo** (WinSCP: SFTP, host `<IP>`, port 22, user `<user>`, file `/home/<user>/certs/rootCA11.crt`). Ya PowerShell: `scp <user>@<IP>:/home/<user>/certs/rootCA11.crt .`
2. **Root trust karo:** `Win+R` > `certmgr.msc` > Trusted Root Certification Authorities par right-click > All Tasks > Import > `rootCA11.crt` > store: Trusted Root Certification Authorities > warning accept karo.
3. **Hosts file:** Notepad as Administrator > `C:\Windows\System32\drivers\etc\hosts` (filter: All Files) > last mein add karo:
   ```
   <IP>   www.<domain>
   ```
4. **Check:** `ping <IP>`, `ping www.<domain>`, phir browser mein `https://www.<domain>`.

**Kabhi koi `.key` file Windows mein import ya share mat karo.** Sirf `rootCA11.crt` trust hota hai.

## 10. Common errors

| Problem | Karan | Solution |
|---|---|---|
| `Select your real LAN IP` | Virtual interface (`br-...`) ka IP diya | `ip -br a` se `eth0`/`ens33`/`wlan0` wala IP lo |
| `cp: cannot stat '/etc/bind/db.local'` | Template file nahi hai | `cp` skip karo, `tee` wala command chalao |
| Browser: name mismatch | SAN mein domain nahi | SAN mein `DNS:www.<domain>` daalo, cert dobara banao |
| Browser: not trusted | Root Windows mein import nahi hua | Step 9.2 dobara karo |
| Apache start nahi hota | Key encrypted hai ya key/cert match nahi | Unencrypted key export karo, `md5sum` check karo |
| Apache: permission denied | Home folder ki files read nahi hui | `/etc/ssl` wala option use karo |
| `dig` kuch nahi deta | Zone file ya Serial galat | `named-checkzone` chalao, Serial badhao, bind9 restart |
| Website khulti nahi Windows par | IP reach nahi ho raha | VM network Bridged rakho, `ping <IP>` check karo |

## 11. Security notes

- Lab mein `-nodes` (bina passphrase ki key) use hui hai. Real setup mein keys ko passphrase se protect karo.
- Root aur Sub CA ki private keys server par nahi rakhte.
- Website cert ki validity 1 saal hai. Expire hone se pehle naya cert banao.
