-- sp_ValidateDuplikat.sql
-- Sprawdza, czy w tabeli istnieją duplikaty po zestawie kolumn z dbo.reguly_walidacji.parametry (lista rozdzielona przecinkami).
-- Generyczna dla typu reguły 'duplikat' (sql/nauka/13). Liczy liczbę grup-duplikatów, nie liczbę nadmiarowych wierszy.
USE NestBase;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ValidateDuplikat
    @regula_id INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @tabela NVARCHAR(100);
    DECLARE @parametry NVARCHAR(500);

    SELECT
        @tabela = tabela,
        @parametry = parametry
    FROM dbo.reguly_walidacji
    WHERE id = @regula_id
        AND typ_reguly = N'duplikat';

    IF @tabela IS NULL OR @parametry IS NULL
    BEGIN
        RAISERROR (N'Reguła %d nie istnieje albo nie jest typu duplikat.', 16, 1, @regula_id);
        RETURN;
    END

    DECLARE @lista_kolumn NVARCHAR(500);

    SELECT @lista_kolumn = STRING_AGG(QUOTENAME(TRIM(value)), N', ')
    FROM STRING_SPLIT(@parametry, N',');

    DECLARE @sql NVARCHAR(MAX);
    DECLARE @liczba_bledow INT;

    SET @sql = N'SELECT @liczba_bledow_out = COUNT(*)
FROM (
    SELECT ' + @lista_kolumn + N'
    FROM ' + QUOTENAME(@tabela) + N'
    GROUP BY ' + @lista_kolumn + N'
    HAVING COUNT(*) > 1
) AS duplikaty';

    EXEC
        sp_executesql @sql,
        N'@liczba_bledow_out INT OUTPUT',
        @liczba_bledow_out = @liczba_bledow OUTPUT;

    INSERT INTO dbo.wyniki_walidacji (regula_id, liczba_bledow, szczegoly)
    VALUES (@regula_id, @liczba_bledow, N'Grupy duplikatów w ' + @tabela + N' po kolumnach: ' + @parametry);
END
GO
