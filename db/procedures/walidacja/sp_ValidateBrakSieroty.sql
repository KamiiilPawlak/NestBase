-- sp_ValidateBrakSieroty.sql
-- Sprawdza, czy wartość w kolumnie wskazanej przez regułę @regula_id istnieje w tabeli referencyjnej (kolumna "nazwa").
-- Generyczna dla typu reguły 'brak_sieroty' - tabela/kolumna/tabela_referencyjna z dbo.reguly_walidacji (sql/nauka/12).
USE NestBase;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ValidateBrakSieroty
    @regula_id INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @tabela NVARCHAR(100);
    DECLARE @kolumna NVARCHAR(100);
    DECLARE @tabela_referencyjna NVARCHAR(100);

    SELECT
        @tabela = tabela,
        @kolumna = kolumna,
        @tabela_referencyjna = tabela_referencyjna
    FROM dbo.reguly_walidacji
    WHERE id = @regula_id
        AND typ_reguly = N'brak_sieroty';

    IF @tabela IS NULL OR @kolumna IS NULL OR @tabela_referencyjna IS NULL
    BEGIN
        RAISERROR (N'Reguła %d nie istnieje albo nie jest typu brak_sieroty.', 16, 1, @regula_id);
        RETURN;
    END

    DECLARE @sql NVARCHAR(MAX);
    DECLARE @liczba_bledow INT;

    SET @sql = N'SELECT @liczba_bledow_out = COUNT(*)
FROM ' + QUOTENAME(@tabela) + N' AS s
LEFT JOIN ' + QUOTENAME(@tabela_referencyjna) + N' AS r
    ON s.' + QUOTENAME(@kolumna) + N' = r.nazwa
WHERE s.' + QUOTENAME(@kolumna) + N' IS NOT NULL
    AND r.nazwa IS NULL';

    EXEC
        sp_executesql @sql,
        N'@liczba_bledow_out INT OUTPUT',
        @liczba_bledow_out = @liczba_bledow OUTPUT;

    INSERT INTO dbo.wyniki_walidacji (regula_id, liczba_bledow, szczegoly)
    VALUES (@regula_id, @liczba_bledow, N'Kolumna ' + @kolumna + N' w tabeli ' + @tabela + N' nie ma dopasowania w ' + @tabela_referencyjna + N'.nazwa');
END
GO
