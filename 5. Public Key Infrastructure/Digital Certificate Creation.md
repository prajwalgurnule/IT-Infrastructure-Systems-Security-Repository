# Phase 1: Create the Certificate Hierarchy in XCA
First, open XCA and create a new database (File > New DataBase), setting a password to protect your private keys.

## Generate the Root CA Certificate
Go to the Certificates tab and click New Certificate.
Source tab: Select Create a self signed certificate. Under Template for the new certificate, select [default] CA and click Apply all.

Subject tab: Fill in Internal Name (e.g., Root-CA) and Common Name (commonName, e.g., My Root CA), along with Country/Organization fields. 
              Click Generate a new key (RSA 2048 or 4096 bits) and confirm.

Extensions tab: Ensure Type is set to Certification Authority and Path Length is 1 (allows one intermediate CA below it).

Click OK to create the Root CA.

Verification: Root-CA appears in the Certificates tab with a green/valid status icon and no parent arrow.


## Generate the Sub-CA (Intermediate) Certificate
In the Certificates tab, select Root-CA and click New Certificate.

Source tab: Select Use this Certificate for signing (ensure Root-CA is selected in the dropdown). Choose the [default] CA template and click Apply all.

Subject tab: Set Internal Name (Sub-CA) and Common Name (My Intermediate CA). Click Generate a new key.

Extensions tab: Keep Type as Certification Authority and set Path Length to 0 (so it can only sign end-entity certificates, not more CAs).

Click OK.

Verification: Sub-CA appears indented directly beneath Root-CA in the certificate tree.


## Generate the End-Entity (Server / Signing) Certificate
Select Sub-CA in the Certificates tab and click New Certificate.

Source tab: Select Use this Certificate for signing (Sub-CA). Under Template, select [default] TLS_server (or [default] TLS_client if strictly for user signing; 
            both work in Acrobat if key usages allow signing) and click Apply all.

Subject tab: Set Internal Name (Signing-Cert), Common Name (your name or server FQDN), and emailAddress. Click Generate a new key.

Extensions tab: Confirm Type is End Entity.

Key usage tab: Ensure Digital Signature and Non Repudiation (Content Commitment) are highlighted in Key usage. 
                Under Extended key usage, keep TLS Web Server Authentication and add E-mail Protection (or Document Signing if listed) 
                so Adobe Acrobat recognizes it as a valid signing credential.

Click OK.

Verification: Signing-Cert appears indented under Sub-CA, completing your 3-tier hierarchy (Root-CA → Sub-CA → Signing-Cert).



# Phase 2: Export from XCA and Import into Windows certmgr
Windows and Adobe Acrobat require the Root and Sub-CA public certificates to establish trust, and the End-Entity certificate bundled 
with its private key (.pfx/.p12) to sign documents.

## Export Certificates from XCA
In XCA's Certificates tab:

Select Root-CA → click Export → choose PEM (*.crt) format → save as Root-CA.crt.

Select Sub-CA → click Export → choose PEM (*.crt) format → save as Sub-CA.crt.

Select Signing-Cert → click Export → choose PKCS #12 chain (*.pfx) (this bundles the certificate, its private key, and the CA chain) 
                    → enter an export password when prompted and save as Signing-Cert.pfx.

Verification: You have three files saved locally: Root-CA.crt, Sub-CA.crt, and Signing-Cert.pfx.


## Import into Windows Certificate Manager
Press Win + R, type certmgr.msc, and press Enter.

Trust the Root CA: Expand Trusted Root Certification Authorities → right-click Certificates → All Tasks > Import → browse to Root-CA.crt 
                                    → finish the wizard (click Yes on the Windows security warning).

Import the Intermediate CA: Expand Intermediate Certification Authorities → right-click Certificates → All Tasks > Import → browse to Sub-CA.crt 
                                    → finish the wizard.

Import your Signing Certificate + Private Key: Expand Personal → right-click Certificates → All Tasks > Import → change the file filter to 
                                  Personal Information Exchange (.pfx;.p12) → select Signing-Cert.pfx → enter the export password → finish the wizard.

Verification: Open Signing-Cert under Personal > Certificates. The General tab must state "You have a private key that corresponds to this certificate," 
              and the Certification Path tab must show all three tiers 
              (My Root CA → My Intermediate CA → Signing-Cert) with "This certificate is OK."


# Phase 3: Sign a PDF in Adobe Acrobat
Adobe Acrobat automatically reads certificates stored in the Windows Certificate Store (Personal store) once configured.

## Enable Windows Certificate Store Integration in Acrobat
Open Adobe Acrobat and go to Menu (or Edit) > Preferences.

Select Signatures from the left sidebar.

Under Creation & Appearance, click More.... Ensure Default Signing Method is set to Adobe Default Security.

Go back to Signatures preferences, click More... under Identities & Trusted Certificates, select Digital IDs on the left, 

and verify your Signing-Cert appears under Windows Digital IDs.

Verification: Your Signing-Cert is listed with Usage: Digital Signatures in Acrobat's Digital IDs panel.


## Digitally Sign the PDF
Open the PDF you want to sign in Adobe Acrobat.

Go to All tools > Use a certificate (or Tools > Certificates in older layouts) and click Digitally Sign.

Click and drag a rectangle on the PDF page where you want the signature box to appear.

Select Signing-Cert from the list of Digital IDs and click Continue.

Review the signature appearance preview, click Sign, and save the newly signed PDF file.

Verification: A green checkmark or blue ribbon banner appears at the top of the PDF reading "Signed and all signatures are valid." 

Clicking the signature panel shows the full trust chain back to My Root CA.
