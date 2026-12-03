-- sp_ValidateTekstWLiczbie.sql
-- Sprawdza, czy wartość w kolumnie wskazanej przez regułę @regula_id jest niekonwertowalna na liczbę (a nie pusta/NULL).
-- Generyczna dla typu reguły 'tekst_w_liczbie' - kolumna/tabela z dbo.reguly_walidacji (sql/nauka/14).
USE NestBase;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ValidateTekstWLiczbie
    @regula_id INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @tabela NVARCHAR(100);
    DECLARE @kolumna NVARCHAR(100);

    SELECT
        @tabela = tabela,
        @kolumna = kolumna
    FROM dbo.reguly_walidacji
    WHERE id = @regula_id
        AND typ_reguly = N'tekst_w_liczbie';

    IF @tabela IS NULL OR @kolumna IS NULL
    BEGIN
        RAISERROR (N'Reguła %d nie istnieje albo nie jest typu tekst_w_liczbie.', 16, 1, @regula_id);
        RETURN;
    END

    DECLARE @sql NVARCHAR(MAX);
    DECLARE @liczba_bledow INT;

    SET @sql = N'SELECT @liczba_bledow_out = COUNT(*)
FROM ' + QUOTENAME(@tabela) + N'
WHERE ' + QUOTENAME(@kolumna) + N' IS NOT NULL
    AND LTRIM(RTRIM(' + QUOTENAME(@kolumna) + N')) <> N''''
    AND TRY_CONVERT(DECIMAL(18, 2), ' + QUOTENAME(@kolumna) + N') IS NULL';

    EXEC
        sp_executesql @sql,
        N'@liczba_bledow_out INT OUTPUT',
        @liczba_bledow_out = @liczba_bledow OUTPUT;

    INSERT INTO dbo.wyniki_walidacji (regula_id, liczba_bledow, szczegoly)
    VALUES (@regula_id, @liczba_bledow, N'Kolumna ' + @kolumna + N' w tabeli ' + @tabela + N' zawiera tekst niekonwertowalny na liczbę');
END
GO

wąż = pygame.draw.rect(ekran, (0, 255, 0), [waz_x, waz_y, ROZMIAR_BLOKU, ROZMIAR_BLOKU])
