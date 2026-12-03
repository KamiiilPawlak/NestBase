# NestBase — przepływ danych: staging → walidacja → promocja

Rozwinięcie diagramu z [`architecture.md`](architecture.md) §1, etap "staging_import → tabele docelowe" — skąd wiadomo, co dokąd idzie i w jakiej kolejności.

## 1. Etapy

| Etap | Co robi | Mechanizm | Stan |
|---|---|---|---|
| 1. Import CSV | Jeden płaski wiersz CSV → jeden wiersz `staging_import`, bez żadnych ograniczeń integralności | `tools/generate_data.py` / `tools/run_validation.py` (BULK INSERT) | gotowe (generator) |
| 2. Walidacja | Każda aktywna reguła z `reguly_walidacji` odpalana przez swoją procedurę `sp_Validate*`, wynik (liczba błędów + szczegóły) zapisany do `wyniki_walidacji` | `db/procedures/walidacja/*.sql` | gotowe (3 z docelowych typów reguł) |
| 3. Promocja | Wiersze `staging_import` **bez błędów** rozbite na insercje do tabel docelowych, w ustalonej kolejności (sekcja 3) | `sp_PromoteStaging` (nazwa przykładowa) | **nieistniejące — następny krok** |
| 4. Domenowe operacje | Rozkrój, zlecenia cięcia, pomiary jakości — liczone z już czystych danych w tabelach docelowych | procedury/funkcje T-SQL | planowane |
| 5. Korekta + audyt | Każda zmiana w tabelach docelowych przez trigger `AFTER UPDATE/DELETE` do `audyt_zmian` | `db/procedures/audyt/` | planowane |

## 2. Mapowanie kolumn `staging_import` → tabela docelowa

Jeden wiersz `staging_import` jest **płaski** — niesie fragmenty trzech encji naraz. Mapowanie jest stałe, zaszyte w kodzie promocji (nie ma kolumny-dyskryminatora typu `typ_rekordu` — ta opcja była rozważana i odrzucona, patrz `research/architecture/05-struktura-stagingu.md`).

| Kolumny `staging_import` | Tabela docelowa | Uwaga |
|---|---|---|
| `klient_nazwa`, `klient_miasto`, `klient_region` | `klienci` | wstawiane raz na unikalną kombinację — kolejne wiersze z tym samym klientem muszą go znaleźć, nie zduplikować |
| `zamowienie_data`, `zamowienie_status` | `zamowienia` | wymaga `klient_id` z kroku powyżej |
| `material_nazwa` | `materialy` (lookup, nie insert) | materiały są danymi referencyjnymi, seedowanymi migracją — promocja tylko je **czyta** (`brak_sieroty` już to zweryfikował) |
| `grubosc_mm` + `material_nazwa` | `grubosci_materialow` (lookup) | FK złożony `(material_id, grubosc_mm)` |
| `nazwa_czesci`, `szerokosc_mm`, `wysokosc_mm`, `dlugosc_ciecia_mm`, `liczba_przebic`, `ilosc`, `cena_jednostkowa` | `pozycje_zamowienia` | wymaga `zamowienie_id`, `material_id`, `grubosc_mm` z kroków powyżej |
| `nazwa_pliku`, `numer_wiersza`, `data_importu` | *(nigdzie)* | metadane importu, zostają tylko w `staging_import` — do raportu błędów, nie do tabel docelowych |

## 3. Kolejność insercji przy promocji

Kolejność wynika z FK — rodzic musi istnieć, zanim wstawi się dziecko:

1. `klienci` — `INSERT ... WHERE NOT EXISTS` po `(nazwa, miasto)`, żeby nie duplikować klienta już wstawionego z wcześniejszego wiersza paczki.
2. `zamowienia` — `klient_id` pobrany przez `SELECT id FROM klienci WHERE nazwa = ... AND miasto = ...` (albo `OUTPUT` z kroku 1, jeśli ten sam batch).
3. `pozycje_zamowienia` — `zamowienie_id` z kroku 2, `material_id`/`grubosc_mm` z lookupu w danych referencyjnych (nie insert — materiały już istnieją).

Warunek wejścia do całego kroku 3 (promocji): wiersz `staging_import` ma **zero** błędów w `wyniki_walidacji` powiązanych z jego `numer_wiersza`/`nazwa_pliku`. Dopiero taki wiersz przechodzi przez insercje 1→2→3.

## 4. Źródła

- [`architecture.md`](architecture.md) §1 — diagram całego przepływu (staging → walidacja → domena → audyt).
- [`slownik-danych.md`](slownik-danych.md) — pełny schemat kolumn `staging_import`, `reguly_walidacji`, `wyniki_walidacji`.
- [`research/architecture/05-struktura-stagingu.md`](../research/architecture/05-struktura-stagingu.md) — decyzja "jedna płaska tabela, bez dyskryminatora".
- [`research/architecture/04-silnik-walidacji.md`](../research/architecture/04-silnik-walidacji.md) — decyzja "reguła jako metadane, nie dynamiczny SQL".
