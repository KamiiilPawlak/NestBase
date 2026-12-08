-- vw_RaportBledowWalidacji.sql
-- Raport błędów: dla każdej aktywnej reguły pokazuje wynik jej najnowszego
-- uruchomienia (sp_RunValidation dopisuje nowe wiersze do wyniki_walidacji
-- przy każdym odpaleniu, więc bez tego widoku widać by było całą historię).
USE NestBase;
GO

CREATE OR ALTER VIEW dbo.vw_RaportBledowWalidacji
AS
SELECT
    r.id AS regula_id,
    r.typ_reguly,
    r.tabela,
    r.kolumna,
    r.opis,
    w.data_uruchomienia,
    w.liczba_bledow,
    w.szczegoly
FROM dbo.reguly_walidacji AS r
INNER JOIN dbo.wyniki_walidacji AS w ON w.regula_id = r.id
WHERE r.aktywna = 1
    AND w.data_uruchomienia = (
        SELECT MAX(w2.data_uruchomienia)
        FROM dbo.wyniki_walidacji AS w2
        WHERE w2.regula_id = r.id
    );
GO
