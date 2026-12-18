$folder = [Environment]::GetFolderPath("Desktop")

$inputFile = Join-Path $folder "domeny.txt"
$outputCSV = Join-Path $folder "wyniki_dns.csv"
$outputTXT = Join-Path $folder "adresy_ip.txt"

$wyniki = @()
$unikalneIP = [System.Collections.Generic.HashSet[string]]::new()

$linie = Get-Content -LiteralPath $inputFile -Encoding UTF8

$hosty = foreach ($linia in $linie) {

    $linia = $linia.Trim()

    if (
        [string]::IsNullOrWhiteSpace($linia) -or
        $linia.StartsWith("#") -or
        $linia -match '^\[.*\]$'
    ) {
        continue
    }

    try {
        if ($linia -match '^https?://') {
            $uri = [uri]$linia
            $hostName = $uri.Host
        }
        else {
            $hostName = $linia
        }

        $hostName.TrimEnd(".").ToLowerInvariant()
    }
    catch {
        Write-Warning "Niepoprawny wpis: $linia"
    }
}

$hosty = @($hosty | Sort-Object -Unique)

$licznik = 0

foreach ($hostName in $hosty) {

    $licznik++

    Write-Progress `
        -Activity "Rozwiazywanie domen" `
        -Status "$licznik / $($hosty.Count): $hostName" `
        -PercentComplete (($licznik / $hosty.Count) * 100)

    $adresy = @()
    $status = "OK"

    $ipParsed = $null

    if ([System.Net.IPAddress]::TryParse(
        $hostName,
        [ref]$ipParsed
    )) {
        $adresy = @($ipParsed.IPAddressToString)
        $status = "IP w URL"
    }
    else {
        try {
            $rekordy = Resolve-DnsName `
                -Name $hostName `
                -Type A `
                -DnsOnly `
                -ErrorAction Stop

            $adresy += @(
                $rekordy |
                Where-Object { $_.Type -eq "A" } |
                Select-Object -ExpandProperty IPAddress
            )

            $rekordy6 = Resolve-DnsName `
                -Name $hostName `
                -Type AAAA `
                -DnsOnly `
                -ErrorAction SilentlyContinue

            $adresy += @(
                $rekordy6 |
                Where-Object { $_.Type -eq "AAAA" } |
                Select-Object -ExpandProperty IPAddress
            )
        }
        catch {
            $status = "BRAK DNS / BLAD"
        }
    }

    $adresy = @(
        $adresy |
        Where-Object { $_ } |
        Sort-Object -Unique
    )

    if ($adresy.Count -eq 0) {
        $wyniki += [PSCustomObject]@{
            Domena = $hostName
            IP = ""
            Status = $status
        }
    }
    else {
        foreach ($ip in $adresy) {

            [void]$unikalneIP.Add($ip)

            $wyniki += [PSCustomObject]@{
                Domena = $hostName
                IP = $ip
                Status = $status
            }
        }
    }

    Write-Host "$hostName -> $($adresy -join ', ')"
}

Write-Progress -Activity "Rozwiazywanie domen" -Completed

$wyniki |
    Export-Csv `
        -Path $outputCSV `
        -Delimiter ";" `
        -NoTypeInformation `
        -Encoding UTF8

$unikalneIP |
    Sort-Object |
    Set-Content -Path $outputTXT -Encoding UTF8

Write-Host ""
Write-Host "GOTOWE!" -ForegroundColor Green
Write-Host "Sprawdzono hostow: $($hosty.Count)"
Write-Host "Unikalnych IP: $($unikalneIP.Count)"
Write-Host "CSV: $outputCSV"
Write-Host "TXT: $outputTXT"