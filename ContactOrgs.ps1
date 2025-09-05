start-transcript

# CSV importálása
$mb = Import-CSV .\users.csv

# EWS assembly betöltése
[void][Reflection.Assembly]::LoadFile("C:\Program Files\Microsoft\Exchange Server\V15\Bin\Microsoft.Exchange.WebServices.dll")

# Tanúsítvány figyelmen kívül hagyása self-signed esetén
if (-not ("TrustAllCertsPolicy" -as [type])) {
    Add-Type @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(
        ServicePoint srvPoint, X509Certificate certificate,
        WebRequest request, int certificateProblem) { return true; }
}
"@
}
[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Basic Auth előkészítés
$User = "MUZEUM\admin"
$Password = "jelszo!"
$pair = "$($User):$($Password)"
$bytes = [System.Text.Encoding]::UTF8.GetBytes($pair)
$base64 = [Convert]::ToBase64String($bytes)
$authHeader = @{ Authorization = "Basic $base64" }

# EWS URL
$EwsUrl = (Get-WebServicesVirtualDirectory -Server "MMKMS-XCH03").InternalUrl.AbsoluteUri

foreach ($mbox in $mb) {

    # Ellenőrizzük, hogy a mailbox létezik-e
    try {
        $userMailbox = Get-Mailbox $mbox.username
    } catch {
        Write-Host "Nincs ilyen user: $($mbox.username)"
        continue
    }

    Write-Host "Processing mailbox: $($userMailbox.SamAccountName)"

    # EWS service létrehozása
    $service = New-Object Microsoft.Exchange.WebServices.Data.ExchangeService([Microsoft.Exchange.WebServices.Data.ExchangeVersion]::Exchange2013_SP1)
    $service.Url = New-Object Uri($EwsUrl)
    $domain, $username = $User.Split('\')
    $service.Credentials = New-Object Microsoft.Exchange.WebServices.Data.WebCredentials($username, $Password, $domain)



    # Impersonation beállítása
    $service.ImpersonatedUserId = New-Object Microsoft.Exchange.WebServices.Data.ImpersonatedUserId(
        [Microsoft.Exchange.WebServices.Data.ConnectingIdType]::SmtpAddress,
        $userMailbox.PrimarySMTPAddress
    )
    Write-Host "Impersonating User: $($service.ImpersonatedUserId.Id)"

    # RootFolder bind Basic Auth-al (HttpWebRequest használatával)
    try {
        
        $RootFolder = [Microsoft.Exchange.WebServices.Data.Folder]::Bind(
            $service,
            [Microsoft.Exchange.WebServices.Data.WellKnownFolderName]::MsgFolderRoot
        )
        Write-Host "Root folder loaded successfully for $($userMailbox.SamAccountName)"
    } catch {
        Write-Error "Failed to bind to root folder: $($_.Exception.Message)"
    }
}

stop-transcript
