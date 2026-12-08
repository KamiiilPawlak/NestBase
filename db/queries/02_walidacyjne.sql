-- 02_walidacyjne.sql
-- 8 zapytań walidacyjnych nad dbo.staging_import — statyczny SQL,
-- w odróżnieniu od generycznych procedur w db/procedures/walidacja/.
-- Kontekst: sql/nauka/18-zapytania-raportowe-i-walidacyjne.md
-- Zwracają konkretne wiersze (z numer_wiersza), nie tylko licznik.
USE NestBase;
GO

-- 13. Wiersze z ceną ujemną lub zerową.
-- Cel biznesowy: cena <= 0 nie może trafić na fakturę/kartę zlecenia —
-- oczekiwane 8 wierszy (PLAN_BLEDOW['wartosc_ujemna'] w generate_data.py).
SELECT
    numer_wiersza,
    klient_nazwa,
    material_nazwa,
    cena_jednostkowa
FROM dbo.staging_import
WHERE TRY_CONVERT(DECIMAL(18, 2), cena_jednostkowa) <= 0;

-- 14. Wiersze z materiałem-sierotą.
-- Cel biznesowy: pozycja z materiałem, który nie istnieje w katalogu materiałów,
-- nie da się wycenić (brak gęstości/ceny) — oczekiwane 15 wierszy.
SELECT
    s.numer_wiersza,
    s.material_nazwa
FROM dbo.staging_import AS s
LEFT JOIN dbo.materialy AS m ON m.nazwa = s.material_nazwa
WHERE s.material_nazwa IS NOT NULL
    AND m.nazwa IS NULL;

-- 15. Duplikaty klienta (ta sama nazwa + miasto w kilku wierszach importu).
-- Cel biznesowy: podejrzenie, że ten sam klient trafił do importu dwa razy
-- (błąd pliku źródłowego), nie że to naturalnie wracający klient —
-- oczekiwane 10 grup (PLAN_BLEDOW['duplikat']).
SELECT
    klient_nazwa,
    klient_miasto,
    COUNT(*) AS liczba_wierszy
FROM dbo.staging_import
GROUP BY klient_nazwa, klient_miasto
HAVING COUNT(*) > 1;

-- 16. Wiersze z nienumeryczną grubością.
-- Cel biznesowy: grubosc_mm musi być liczbą, żeby dało się policzyć masę
-- i koszt materiału — oczekiwane 5 wierszy (PLAN_BLEDOW['tekst_w_liczbie']).
SELECT
    numer_wiersza,
    grubosc_mm
FROM dbo.staging_import
WHERE grubosc_mm IS NOT NULL
    AND LTRIM(RTRIM(grubosc_mm)) <> N''
    AND TRY_CONVERT(DECIMAL(18, 2), grubosc_mm) IS NULL;

-- 17. Wiersze z brakującymi wymaganymi polami.
-- Cel biznesowy: wiersz bez nazwy klienta, materiału lub ilości nie da się
-- w ogóle przenieść do tabel docelowych (NOT NULL tam wymaga tych danych).
SELECT
    numer_wiersza,
    klient_nazwa,
    material_nazwa,
    ilosc
FROM dbo.staging_import
WHERE klient_nazwa IS NULL
    OR LTRIM(RTRIM(klient_nazwa)) = N''
    OR material_nazwa IS NULL
    OR LTRIM(RTRIM(material_nazwa)) = N''
    OR ilosc IS NULL
    OR LTRIM(RTRIM(ilosc)) = N'';

-- 18. Wiersze z nierozpoznanym statusem zamówienia.
-- Cel biznesowy: status poza dozwolonym słownikiem (zgodnym z CHECK na
-- dbo.zamowienia.status) zablokowałby wstawienie wiersza do tabeli docelowej.
SELECT
    numer_wiersza,
    zamowienie_status
FROM dbo.staging_import
WHERE zamowienie_status NOT IN (N'nowe', N'potwierdzone', N'w_realizacji', N'zakonczone', N'anulowane');

-- 19. Wiersze z datą zamówienia, której nie da się skonwertować na datę.
-- Cel biznesowy: zamowienie_data jest tekstem w stagingu właśnie na wypadek
-- takich błędów — bez tej kontroli zły format wywaliłby się dopiero przy
-- wstawianiu do dbo.zamowienia.data.
SELECT
    numer_wiersza,
    zamowienie_data
FROM dbo.staging_import
WHERE zamowienie_data IS NOT NULL
    AND LTRIM(RTRIM(zamowienie_data)) <> N''
    AND TRY_CONVERT(DATE, zamowienie_data) IS NULL;

-- 20. Podsumowanie liczby błędów per reguła — szybki "raport błędów" jednym zapytaniem.
-- Cel biznesowy: zamiast odpytywać 7 zapytań z osobna, jeden widok z liczbami
-- do szybkiego sprawdzenia "ile w ogóle jest problemów w tej paczce importu".
SELECT N'cena_ujemna_lub_zero' AS typ_bledu, COUNT(*) AS liczba_bledow
FROM dbo.staging_import
WHERE TRY_CONVERT(DECIMAL(18, 2), cena_jednostkowa) <= 0
UNION ALL
SELECT N'material_sierota', COUNT(*)
FROM dbo.staging_import AS s
LEFT JOIN dbo.materialy AS m ON m.nazwa = s.material_nazwa
WHERE s.material_nazwa IS NOT NULL AND m.nazwa IS NULL
UNION ALL
SELECT N'grubosc_niekonwertowalna', COUNT(*)
FROM dbo.staging_import
WHERE grubosc_mm IS NOT NULL
    AND LTRIM(RTRIM(grubosc_mm)) <> N''
    AND TRY_CONVERT(DECIMAL(18, 2), grubosc_mm) IS NULL
UNION ALL
SELECT N'status_nierozpoznany', COUNT(*)
FROM dbo.staging_import
WHERE zamowienie_status NOT IN (N'nowe', N'potwierdzone', N'w_realizacji', N'zakonczone', N'anulowane');
