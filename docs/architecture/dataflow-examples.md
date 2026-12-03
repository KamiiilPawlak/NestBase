# NestBase — przykład: konkretne wiersze przez cały przepływ

Towarzyszy [`dataflow-architecture.md`](dataflow-architecture.md) — tu na 6 konkretnych wierszach widać, co dokładnie robi każdy etap. Błędy wstrzyknięte celowo, tak jak robi to `tools/generate_data.py` (`PLAN_BLEDOW`).

## 1. Przykładowy CSV (plik `paczka_2026_03.csv`)

| wiersz | klient_nazwa | klient_miasto | material_nazwa | grubosc_mm | cena_jednostkowa |
|---|---|---|---|---|---|
| 1 | Hutmal Sp. z o.o. | Poznań | Stal S235 | 3.0 | 24.50 |
| 2 | Metalplast Sp. z o.o. | Gdańsk | **Mosiądz CW508L** | 5.0 | 18.00 |
| 3 | Stalbud S.A. | Kraków | Stal S235 | 3.0 | 32.00 |
| 4 | Konstal Sp. z o.o. | Łódź | Aluminium 5754 | 5.0 | **-15.00** |
| 5 | Stalbud S.A. | Kraków | Stal nierdzewna 304 | 3.0 | 41.00 |
| 6 | Profilex Sp. z o.o. | Katowice | Stal S235 | **trzy** | 19.00 |

(pokazane tylko kolumny istotne dla przykładu — pozostałe: `zamowienie_data`, `zamowienie_status`, `nazwa_czesci`, wymiary, `ilosc` mają poprawne, losowe wartości, nieistotne dla błędów)

**Celowo wstrzyknięte błędy:**
- wiersz 2: `material_nazwa` wskazuje na materiał, którego nie ma w `materialy` → sierota
- wiersz 4: `cena_jednostkowa` ujemna → wartość niedodatnia
- wiersz 5: ten sam `klient_nazwa`+`klient_miasto` co wiersz 3 → duplikat klienta
- wiersz 6: `grubosc_mm` = tekst "trzy", nie liczba → tekst w polu liczbowym
- wiersz 1: brak błędów — jedyny wiersz, który ostatecznie przejdzie dalej

## 2. Krok: import do `staging_import`

`BULK INSERT`/`executemany` wczytuje CSV **bez żadnej konwersji i bez odrzucania** — kolumny `staging_import` są `NVARCHAR`, więc `"trzy"` i `"-15.00"` wchodzą tak samo łatwo jak poprawne wartości. Każdy wiersz dostaje `id` (PK własny) i `numer_wiersza` (numer z pliku, do raportu błędów).

| id (PK) | numer_wiersza | klient_nazwa | material_nazwa | grubosc_mm | cena_jednostkowa |
|---|---|---|---|---|---|
| 101 | 1 | Hutmal Sp. z o.o. | Stal S235 | 3.0 | 24.50 |
| 102 | 2 | Metalplast Sp. z o.o. | Mosiądz CW508L | 5.0 | 18.00 |
| 103 | 3 | Stalbud S.A. | Stal S235 | 3.0 | 32.00 |
| 104 | 4 | Konstal Sp. z o.o. | Aluminium 5754 | 5.0 | -15.00 |
| 105 | 5 | Stalbud S.A. | Stal nierdzewna 304 | 3.0 | 41.00 |
| 106 | 6 | Profilex Sp. z o.o. | Stal S235 | trzy | 19.00 |

Nic nie zostało odrzucone — to jest cel tabeli bez `CHECK`/`FK` (patrz `slownik-danych.md`).

## 3. Krok: walidacja — po jednej regule naraz

Każda z 4 aktywnych reguł w `reguly_walidacji` odpala swoją procedurę nad **całą** tabelą `staging_import` (nie wierszami pojedynczo) i zapisuje **jeden** wiersz podsumowania do `wyniki_walidacji`:

| regula_id | typ_reguly | procedura | co znajduje w tym przykładzie | liczba_bledow |
|---|---|---|---|---|
| 1 | `wartosc_dodatnia` | `sp_ValidateWartoscDodatnia` | `TRY_CONVERT(DECIMAL, cena_jednostkowa) <= 0` → wiersz 104 (`-15.00`) | 1 |
| 2 | `brak_sieroty` | `sp_ValidateBrakSieroty` | `LEFT JOIN materialy ... WHERE materialy.nazwa IS NULL` → wiersz 102 (`Mosiądz CW508L` nie istnieje) | 1 |
| 3 | `duplikat` | `sp_ValidateDuplikat` | `GROUP BY klient_nazwa, klient_miasto HAVING COUNT(*) > 1` → grupa "Stalbud S.A./Kraków" (wiersze 103, 105) | 1 *(1 grupa duplikatów, nie 2 wiersze — zob. `sql/nauka/13`)* |
| 4 | `tekst_w_liczbie` | `sp_ValidateTekstWLiczbie` | `TRY_CONVERT(DECIMAL, grubosc_mm) IS NULL` → wiersz 106 (`"trzy"`) | 1 |

`wyniki_walidacji` po tym przebiegu:

| id | regula_id | data_uruchomienia | liczba_bledow | szczegoly |
|---|---|---|---|---|
| 1 | 1 | 2026-03-11 08:00 | 1 | Kolumna cena_jednostkowa w tabeli staging_import ma wartość niedodatnią |
| 2 | 2 | 2026-03-11 08:00 | 1 | Kolumna material_nazwa w tabeli staging_import nie ma dopasowania w materialy.nazwa |
| 3 | 3 | 2026-03-11 08:00 | 1 | Grupy duplikatów w staging_import po kolumnach: klient_nazwa,klient_miasto |
| 4 | 4 | 2026-03-11 08:00 | 1 | Kolumna grubosc_mm w tabeli staging_import zawiera tekst niekonwertowalny na liczbę |

**Ważne:** żadna z tych 4 procedur, w obecnej wersji, nie zapisuje **którego konkretnego wiersza** (`numer_wiersza`) dotyczy błąd — tylko zbiorczą liczbę i opis dla całej reguły. Żeby krok 4 (promocja) wiedział, **które konkretne wiersze** przepuścić, `wyniki_walidacji`/procedury muszą zostać rozbudowane o wskazanie wierszy (np. tabela `wyniki_walidacji_szczegoly` z `staging_import_id` per błąd, albo zmiana procedur, żeby zwracały listę `id`). To jest otwarty punkt do domknięcia **przed** napisaniem promocji — nie jest jeszcze zrobiony.

## 4. Krok: promocja — który wiersz dokąd

Zakładając, że krok 3 zostanie rozbudowany tak, by znać `staging_import_id` każdego błędu, do promocji przechodzi **tylko wiersz 101** (odpowiadający `numer_wiersza = 1`) — jedyny bez żadnego błędu:

1. **`klienci`** — `Hutmal Sp. z o.o.` / `Poznań` nie istnieje jeszcze → `INSERT`, dostaje nowe `id = 501`.
2. **`zamowienia`** — nowy wiersz z `klient_id = 501`, dostaje `id = 701`.
3. **`pozycje_zamowienia`** — `zamowienie_id = 701`, `material_id`/`grubosc_mm` znalezione przez lookup w `materialy`/`grubosci_materialow` dla `Stal S235` + `3.0` (już istnieją z `V002`, nie insert).

Wiersze 102, 103, 104, 105, 106 **zostają w `staging_import`** — nie trafiają do żadnej tabeli docelowej, dopóki paczka nie zostanie poprawiona i zaimportowana ponownie (albo poprawiona ręcznie i rewalidowana).

## 5. Podsumowanie

| numer_wiersza | błąd wykryty | trafia do tabel docelowych? |
|---|---|---|
| 1 | brak | **tak** — klienci/zamowienia/pozycje_zamowienia |
| 2 | sierota (materiał) | nie |
| 3 | duplikat klienta | nie |
| 4 | cena niedodatnia | nie |
| 5 | duplikat klienta | nie |
| 6 | tekst w liczbie | nie |
