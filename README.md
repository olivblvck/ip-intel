# whois.ps1 – właściciel, operator i ASN dla listy adresów IP

Skrypt bierze listę adresów IP z pliku `ip.txt` i dla każdego adresu sprawdza:

- **właściciela** i **zakres sieci**, korzystając z RDAP (`rdap.org`),
- **ASN** i **operatora**, korzystając z RIPEstat (`stat.ripe.net`).

Wyniki zapisuje do pliku `wyniki_whois.csv`.

---

## 1. Przygotowanie plików

Utwórz jeden folder i umieść w nim:

```
whois/
├── whois.ps1     ← skrypt
└── ip.txt        ← lista adresów IP
```

Plik `ip.txt` zawiera **jeden adres IP w każdej linii**, przykładowo:

```
8.8.8.8
1.1.1.1
194.204.159.1
2001:4860:4860::8888
```

- W pliku mają być **same adresy**, bez komentarzy i bez zakresów CIDR (np. `10.0.0.0/8`). Nieprawidłowa linia skończy się błędem w kolumnie `Status`.

Plik wynikowy `wyniki_whois.csv` powstaje **w tym samym folderze co skrypt**.

---

## 2. Windows

### Uruchomienie (zalecane)

1. Otwórz folder ze skryptem w Eksploratorze plików.
2. Kliknij pasek adresu, wpisz `powershell` i naciśnij Enter. Otworzy się konsola od razu w tym folderze.
3. Wpisz:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\whois.ps1
   ```

`-ExecutionPolicy Bypass` działa tylko dla tego jednego uruchomienia i nie zmienia ustawień systemu.

### Jeśli masz PowerShell 7

```powershell
pwsh -ExecutionPolicy Bypass -File .\whois.ps1
```

### Możliwe problemy na Windows

| Komunikat / objaw | Rozwiązanie |
|---|---|
| `uruchamianie skryptów jest wyłączone w tym systemie` | Uruchom skrypt z `-ExecutionPolicy Bypass` (patrz wyżej). Możesz też jednorazowo ustawić `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. |
| Skrypt pobrany z internetu albo z maila nie chce się uruchomić | `Unblock-File .\whois.ps1` |
| Okno zamyka się od razu po kliknięciu „Uruchom za pomocą programu PowerShell” | Nie uruchamiaj skryptu dwuklikiem, tylko z otwartej konsoli (patrz wyżej). Wtedy widać postęp i ewentualne błędy. |
| W kolumnie Status: `Nie można utworzyć bezpiecznego kanału SSL/TLS` | Dotyczy starszych systemów z PowerShell 5.1. Dodaj na początku skryptu: `[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12` |
| Wszystkie adresy z błędem 407 lub timeoutem w sieci firmowej | Proxy. W PowerShell 5.1 skrypt sam bierze systemowe proxy razem z Twoim logowaniem do Windows. W PowerShell 7 to nie działa, więc w sieci z proxy uruchamiaj skrypt przez `powershell` (5.1). |

---

## 3. macOS

Skrypt działa na macOS, ale potrzebny jest **PowerShell 7** (`pwsh`).

### Instalacja PowerShell 7 

Przez Homebrew:

```bash
brew install --cask powershell
```

### Uruchomienie

1. Otwórz **Terminal**.
2. Przejdź do folderu ze skryptem. 
3. Uruchom skrypt:

   ```bash
   pwsh -File ./whois.ps1
   ```

Na macOS nie ma blokady skryptów (Execution Policy), więc nic więcej nie trzeba ustawiać.

### Uwagi dla macOS

- **Polskie znaki w Excelu.** PowerShell 7 zapisuje UTF-8 bez znacznika BOM i Excel na Macu może wtedy pokazywać „krzaki” zamiast polskich liter (dotyczy tylko nazw firm ze znakami diakrytycznymi). Żeby tego uniknąć, zmień w skrypcie `-Encoding UTF8` na `-Encoding utf8BOM`. Plik możesz też otworzyć w Numbers.
- **Proxy.** Na Macu skrypt nie pobiera ustawień proxy z systemu. Jeśli jesteś za proxy, ustaw je przed uruchomieniem:

  ```bash
  export HTTPS_PROXY=http://adres-proxy:port
  pwsh -File ./whois.ps1
  ```

---

## 4. Wynik

Podczas pracy skrypt wypisuje `Sprawdzam: <IP>` dla kolejnych adresów, a na końcu:

```
GOTOWE!
Wyniki zapisano w: .../wyniki_whois.csv
```

Plik CSV ma **średnik** jako separator, więc polski Excel otwiera go poprawnie dwuklikiem. Kolumny:

| Kolumna | Zawartość | Źródło |
|---|---|---|
| `IP` | sprawdzany adres | `ip.txt` |
| `Wlasciciel` | organizacja lub osoba z wpisu w rejestrze (rola registrant lub administrative) | RDAP |
| `Operator` | firma, która ma ASN ogłaszający ten adres | RIPEstat |
| `ASN` | numer systemu autonomicznego, np. `AS15169` | RIPEstat |
| `Kraj` | kod kraju z rejestru, np. `PL` | RDAP |
| `Zakres` | zakres przydziału z RDAP; jeśli go brak, prefiks z BGP | RDAP / RIPEstat |
| `NetHandle` | identyfikator wpisu w rejestrze | RDAP |
| `Rejestr` | RIPE, ARIN, APNIC, LACNIC albo AFRINIC | RDAP |
| `Status` | `RDAP OK`, `BGP OK` albo opis błędu | – |

Jeśli w kolumnie `Status` jest `BLAD`, pozostałe pola dla tego adresu mogą być puste albo niepełne.

---

## 5. Czas wykonania skryptu

Skrypt celowo robi przerwy, żeby nie przekroczyć limitów zapytań w API: około **7 sekund na jeden adres IP**, a dłużej, gdy adres jest ogłaszany przez kilka ASN.

| Liczba adresów | Orientacyjny czas |
|---|---|
| 10 | ~1–2 min |
| 100 | ~12 min |
| 500 | ~1 h |

Gdy serwer odpowie, że limit został przekroczony (HTTP 429), skrypt czeka 15 s, potem 30 s, i próbuje ponownie. Pojawi się wtedy komunikat `Limit 429. Czekam ... sekund...`. Tak ma być, nie trzeba nic robić.

Skrypt przerywasz klawiszami **Ctrl+C**. Uwaga: wyniki są zapisywane dopiero na samym końcu, więc po przerwaniu plik CSV nie powstanie.

---

## 6. Wymagania

- Dostęp do internetu (HTTPS do `rdap.org`, serwerów RDAP rejestrów i `stat.ripe.net`).
- Windows: PowerShell 5.1 (wbudowany w Windows 10/11) lub PowerShell 7.
- macOS / Linux: PowerShell 7.
- Nie trzeba zakładać kont ani zdobywać kluczy API.


## 7. Pomysły rozwoju:
 
 
### Nowe źródła danych
 
- [ ] **VirusTotal**: liczba silników oznaczających adres jako złośliwy, reputacja, data ostatniej analizy. Klucz API brany ze zmiennej środowiskowej `VT_API_KEY`, nigdy zapisany w kodzie. Darmowy klucz pozwala na 4 zapytania na minutę.
- [ ] **AbuseIPDB**: ocena nadużyć (abuse confidence score) i liczba zgłoszeń.
- [ ] **Reverse DNS (PTR)**: nazwa hosta dla adresu IP.
- [ ] **Geolokalizacja**: miasto i region, a nie tylko kraj z rejestru.
 
### Poprawki obecnych wyników
 
- [ ] Kolumna `Wlasciciel` brana tylko z roli `registrant`, a gdy jej brak, z nazwy sieci (`name` w RDAP). Dziś trafiają do niej też osoby kontaktowe.
- [ ] Osobne kolumny na zakres przydziału z RDAP i prefiks z BGP, zamiast jednej wspólnej `Zakres`.
- [ ] Ponawianie zapytań także przy błędach serwera (HTTP 500, 502, 503), a nie tylko przy 429.
 
### Wygoda i niezawodność
 
- [ ] Sprawdzanie, czy każda linia w `ip.txt` jest poprawnym adresem IP, i pomijanie komentarzy (`#`).
- [ ] Zapisywanie wyników na bieżąco po każdym adresie, żeby po przerwaniu (Ctrl+C) nic nie przepadło.
- [ ] Wznawianie pracy: pomijanie adresów, które już są w pliku CSV.
- [ ] Parametry wywołania, np. `-InputFile`, `-OutputFile`, `-SkipVirusTotal`.
- [ ] Informacja o postępie z szacowanym czasem do końca.
 
### Inne formaty
 
- [ ] Eksport do JSON (na potrzeby innych narzędzi?).
- [ ] Raport HTML z podświetlonymi adresami oznaczonymi jako złośliwe.
 
