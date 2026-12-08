-- 01_raportowe.sql
-- 12 zapytań raportowych nad tabelami domenowymi/referencyjnymi NestBase.
-- Kontekst: sql/nauka/18-zapytania-raportowe-i-walidacyjne.md
USE NestBase;
GO

-- 1. Ranking materiałów po cenie za kilogram.
-- Cel biznesowy: handlowiec chce wiedzieć, który materiał najbardziej podnosi koszt
-- zamówienia, zanim poda klientowi wycenę.
SELECT
    nazwa,
    gestosc_kg_m3,
    cena_za_kg
FROM dbo.materialy
ORDER BY cena_za_kg DESC;

-- 2. Dostępne grubości i parametry cięcia dla każdego materiału.
-- Cel biznesowy: operator maszyny sprawdza, jakie grubości danego materiału
-- są w ogóle obsługiwane i z jaką prędkością/czasem przebicia.
SELECT
    m.nazwa AS material,
    g.grubosc_mm,
    g.predkosc_ciecia_mm_min,
    g.czas_przebicia_s
FROM dbo.grubosci_materialow AS g
INNER JOIN dbo.materialy AS m ON m.id = g.material_id
ORDER BY m.nazwa, g.grubosc_mm;

-- 3. Maszyny od najdroższej w eksploatacji.
-- Cel biznesowy: przy planowaniu zlecenia warto wiedzieć, która maszyna
-- najbardziej podnosi koszt godziny pracy.
SELECT TOP (5)
    nazwa,
    stawka_godzinowa
FROM dbo.maszyny
ORDER BY stawka_godzinowa DESC;

-- 4. Liczba zamówień per klient.
-- Cel biznesowy: szybki obraz tego, którzy klienci generują najwięcej zamówień
-- (kandydaci do rabatu/priorytetu).
SELECT
    k.nazwa AS klient,
    k.miasto,
    COUNT(z.id) AS liczba_zamowien
FROM dbo.klienci AS k
LEFT JOIN dbo.zamowienia AS z ON z.klient_id = k.id
GROUP BY k.nazwa, k.miasto
ORDER BY liczba_zamowien DESC;

-- 5. Wartość zamówień per klient.
-- Cel biznesowy: ranking klientów po realnej wartości (ilość x cena jednostkowa),
-- nie tylko po liczbie zamówień — klient z jednym dużym zamówieniem może być
-- ważniejszy niż klient z wieloma małymi.
SELECT
    k.nazwa AS klient,
    SUM(pz.ilosc * pz.cena_jednostkowa) AS wartosc_zamowien
FROM dbo.klienci AS k
INNER JOIN dbo.zamowienia AS z ON z.klient_id = k.id
INNER JOIN dbo.pozycje_zamowienia AS pz ON pz.zamowienie_id = z.id
GROUP BY k.nazwa
ORDER BY wartosc_zamowien DESC;

-- 6. Zamówienia bez żadnej pozycji.
-- Cel biznesowy: zamówienie bez pozycji jest niekompletne (nic nie da się wyciąć
-- ani wycenić) — operacyjny sygnał, że ktoś zapomniał dodać pozycje.
SELECT
    z.id AS zamowienie_id,
    z.data,
    z.status
FROM dbo.zamowienia AS z
LEFT JOIN dbo.pozycje_zamowienia AS pz ON pz.zamowienie_id = z.id
WHERE pz.id IS NULL;

-- 7. Najczęściej zamawiane materiały.
-- Cel biznesowy: zakupy/magazyn planują zapas materiału na podstawie tego,
-- co faktycznie się zamawia, nie tylko co jest w katalogu.
SELECT
    m.nazwa AS material,
    COUNT(pz.id) AS liczba_pozycji,
    SUM(pz.ilosc) AS suma_ilosci
FROM dbo.pozycje_zamowienia AS pz
INNER JOIN dbo.materialy AS m ON m.id = pz.material_id
GROUP BY m.nazwa
ORDER BY suma_ilosci DESC;

-- 8. Obciążenie maszyn per status zlecenia.
-- Cel biznesowy: planista chce widzieć, ile zleceń każda maszyna ma w trakcie
-- i ile ma zaplanowanych, żeby wychwycić przeciążoną maszynę.
SELECT
    mz.nazwa AS maszyna,
    zc.status,
    COUNT(*) AS liczba_zlecen
FROM dbo.zlecenia_ciecia AS zc
INNER JOIN dbo.maszyny AS mz ON mz.id = zc.maszyna_id
GROUP BY mz.nazwa, zc.status
ORDER BY mz.nazwa, zc.status;

-- 9. Średni czas realizacji zakończonych zleceń.
-- Cel biznesowy: ile dni realnie mija między zaplanowaniem a zakończeniem
-- zlecenia — wskaźnik do obiecywania terminów nowym klientom.
SELECT
    mz.nazwa AS maszyna,
    AVG(DATEDIFF(DAY, zc.data_planowana, zc.data_zakonczenia)) AS sr_czas_realizacji_dni
FROM dbo.zlecenia_ciecia AS zc
INNER JOIN dbo.maszyny AS mz ON mz.id = zc.maszyna_id
WHERE zc.status = N'zakonczone'
    AND zc.data_zakonczenia IS NOT NULL
GROUP BY mz.nazwa;

-- 10. Wykorzystanie arkusza per wpis w rozkroju.
-- Cel biznesowy: jak dużo materiału faktycznie idzie na części, a jak dużo
-- na odpad — wzór z docs/architecture/slownik-danych.md.
-- Uproszczenie: liczone per wpis rozkroju (jeden arkusz, jedna pozycja), nie
-- agregowane per zlecenie — zgodnie z uproszczonym modelem "półkami".
SELECT
    r.id AS rozkroj_id,
    r.ilosc_na_arkuszu * (pz.szerokosc_mm * pz.wysokosc_mm) / 1000000.0 AS powierzchnia_czesci_m2,
    (ar.szerokosc_mm * ar.wysokosc_mm) / 1000000.0 AS powierzchnia_arkusza_m2,
    (r.ilosc_na_arkuszu * (pz.szerokosc_mm * pz.wysokosc_mm))
        / (ar.szerokosc_mm * ar.wysokosc_mm) AS wykorzystanie
FROM dbo.rozkroj AS r
INNER JOIN dbo.pozycje_zamowienia AS pz ON pz.id = r.pozycja_id
INNER JOIN dbo.arkusze AS ar ON ar.id = r.arkusz_id;

-- 11. Odsetek odrzutów per materiał.
-- Cel biznesowy: kontrola jakości chce wiedzieć, który materiał generuje
-- najwięcej odrzuconych pomiarów — kandydat do zmiany dostawcy/parametrów cięcia.
SELECT
    m.nazwa AS material,
    COUNT(*) AS liczba_pomiarow,
    SUM(CASE WHEN pj.wynik = N'odrzut' THEN 1 ELSE 0 END) AS liczba_odrzutow,
    100.0 * SUM(CASE WHEN pj.wynik = N'odrzut' THEN 1 ELSE 0 END) / COUNT(*) AS procent_odrzutow
FROM dbo.pomiary_jakosci AS pj
INNER JOIN dbo.pozycje_zamowienia AS pz ON pz.id = pj.pozycja_id
INNER JOIN dbo.materialy AS m ON m.id = pz.material_id
GROUP BY m.nazwa
ORDER BY procent_odrzutow DESC;

-- 12. TOP 5 klientów według wartości zamówień w ostatnim roku.
-- Cel biznesowy: do kogo warto zadzwonić pierwszym w kampanii odnowienia
-- współpracy — klienci, którzy niedawno zamawiali najwięcej.
SELECT TOP (5)
    k.nazwa AS klient,
    SUM(pz.ilosc * pz.cena_jednostkowa) AS wartosc_zamowien
FROM dbo.klienci AS k
INNER JOIN dbo.zamowienia AS z ON z.klient_id = k.id
INNER JOIN dbo.pozycje_zamowienia AS pz ON pz.zamowienie_id = z.id
WHERE z.data >= DATEADD(YEAR, -1, SYSDATETIME())
GROUP BY k.nazwa
ORDER BY wartosc_zamowien DESC;
