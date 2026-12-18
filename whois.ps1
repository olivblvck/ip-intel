# Konfiguracja proxy
$proxy = [System.Net.WebRequest]::GetSystemWebProxy()
$proxy.Credentials = [System.Net.CredentialCache]::DefaultNetworkCredentials
[System.Net.WebRequest]::DefaultWebProxy = $proxy

# Pliki
$folder = $PSScriptRoot
$inputFile = Join-Path $folder "ip.txt"
$outputFile = Join-Path $folder "wyniki_whois.csv"

# Funkcja pobierania danych z obsluga limitow
function Get-ApiData {
    param([string]$Url)

    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            return Invoke-RestMethod -Uri $Url -TimeoutSec 30
        }
        catch {
            $response = $_.Exception.Response

            $status = if ($response) {
                [int]$response.StatusCode
            } else {
                0
            }

            if ($status -eq 429 -and $attempt -lt 3) {
                $wait = 15 * $attempt
                Write-Host "Limit 429. Czekam $wait sekund..."
                Start-Sleep -Seconds $wait
            }
            else {
                throw
            }
        }
    }
}

# Pobieranie nazwy organizacji z RDAP
function Get-Owner {
    param($Data)

    $names = @()

    foreach ($entity in @($Data.entities)) {
        if ($null -eq $entity) { continue }

        if ($entity.roles -contains "registrant" -or
            $entity.roles -contains "administrative") {

            $vcard = $entity.vcardArray

            if ($vcard -and $vcard.Count -gt 1) {
                foreach ($field in $vcard[1]) {
                    if ($field[0] -eq "fn" -and $field[3]) {
                        $names += [string]$field[3]
                    }
                    if ($field[0] -eq "org" -and $field[3]) {
                        $names += [string]$field[3]
                    }
                }
            }
        }
    }

    $names = @($names | Where-Object { $_ } | Select-Object -Unique)

    if ($names.Count -gt 0) {
        return ($names -join ", ")
    }

    return ""
}

# Pobieranie listy IP
$ips = @(Get-Content $inputFile | ForEach-Object {
    $_.Trim()
} | Where-Object {
    $_ -ne ""
} | Select-Object -Unique)

$results = @()

foreach ($ip in $ips) {

    Write-Host "Sprawdzam: $ip" -ForegroundColor Cyan

    $owner = ""
    $operator = ""
    $asn = ""
    $country = ""
    $network = ""
    $handle = ""
    $registry = ""
    $status = @()

    # RDAP
    try {
        $rdap = Get-ApiData "https://rdap.org/ip/$ip"

        $owner = Get-Owner $rdap
        $country = $rdap.country
        $handle = $rdap.handle

        if ($rdap.cidr0_cidrs) {
            $network = (@($rdap.cidr0_cidrs | ForEach-Object {
                if ($_.v4prefix) {
                    "$($_.v4prefix)/$($_.length)"
                }
                elseif ($_.v6prefix) {
                    "$($_.v6prefix)/$($_.length)"
                }
            }) -join ", ")
        }
        else {
            $network = "$($rdap.startAddress) - $($rdap.endAddress)"
        }

        # Rejestr na podstawie linkow RDAP
        $links = @($rdap.links | ForEach-Object { $_.href })
        $links = ($links -join " ")

        if ($links -match "ripe\.net") {
            $registry = "RIPE"
        }
        elseif ($links -match "apnic\.net") {
            $registry = "APNIC"
        }
        elseif ($links -match "arin\.net") {
            $registry = "ARIN"
        }
        elseif ($links -match "lacnic\.net") {
            $registry = "LACNIC"
        }
        elseif ($links -match "afrinic\.net") {
            $registry = "AFRINIC"
        }

        $status += "RDAP OK"
    }
    catch {
        $status += "RDAP BLAD: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds 2

    # ASN i operator z RIPEstat
    try {
        $url = "https://stat.ripe.net/data/network-info/data.json?resource=$ip"
        $bgp = Get-ApiData $url

        if ($bgp.data.asns) {
            $asn = (@($bgp.data.asns) | ForEach-Object {
                "AS$_"
            }) -join ", "
        }

        if ($bgp.data.prefix -and -not $network) {
            $network = $bgp.data.prefix
        }

        # Nazwa operatora na podstawie ASN
        if ($bgp.data.asns) {
            $operatorNames = @()

            foreach ($asNumber in @($bgp.data.asns)) {
                $asUrl = "https://stat.ripe.net/data/as-overview/data.json?resource=AS$asNumber"
                $asData = Get-ApiData $asUrl

                if ($asData.data.holder) {
                    $operatorNames += $asData.data.holder
                }

                Start-Sleep -Seconds 2
            }

            $operator = ($operatorNames |
                Select-Object -Unique) -join ", "
        }

        $status += "BGP OK"
    }
    catch {
        $status += "BGP BLAD: $($_.Exception.Message)"
    }

    $results += [PSCustomObject]@{
        IP         = $ip
        Wlasciciel = $owner
        Operator   = $operator
        ASN        = $asn
        Kraj       = $country
        Zakres     = $network
        NetHandle  = $handle
        Rejestr    = $registry
        Status     = ($status -join " | ")
    }

    Start-Sleep -Seconds 3
}

# Zapis CSV
$results | Export-Csv $outputFile `
    -NoTypeInformation `
    -Encoding UTF8 `
    -Delimiter ";"

Write-Host ""
Write-Host "GOTOWE!" -ForegroundColor Green
Write-Host "Wyniki zapisano w: $outputFile"
