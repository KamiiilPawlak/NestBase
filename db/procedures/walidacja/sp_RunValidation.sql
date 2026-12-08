-- sp_RunValidation.sql
-- Odpala walidację dla każdej aktywnej reguły w dbo.reguly_walidacji, wybierając
-- właściwą procedurę sp_Validate* na podstawie typ_reguly (lista skończona, bez
-- dynamicznego SQL - sql/nauka/19). Każda sp_Validate* sama wstawia wynik do
-- dbo.wyniki_walidacji.
USE NestBase;
GO

CREATE OR ALTER PROCEDURE dbo.sp_RunValidation
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @regula_id INT;
    DECLARE @typ_reguly NVARCHAR(50);

    DECLARE regula_cursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT id, typ_reguly
        FROM dbo.reguly_walidacji
        WHERE aktywna = 1;

    OPEN regula_cursor;
    FETCH NEXT FROM regula_cursor INTO @regula_id, @typ_reguly;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        IF @typ_reguly = N'wartosc_dodatnia'
            EXEC dbo.sp_ValidateWartoscDodatnia @regula_id = @regula_id;
        ELSE IF @typ_reguly = N'brak_sieroty'
            EXEC dbo.sp_ValidateBrakSieroty @regula_id = @regula_id;
        ELSE IF @typ_reguly = N'duplikat'
            EXEC dbo.sp_ValidateDuplikat @regula_id = @regula_id;
        ELSE IF @typ_reguly = N'tekst_w_liczbie'
            EXEC dbo.sp_ValidateTekstWLiczbie @regula_id = @regula_id;
        ELSE
            RAISERROR (N'Nieznany typ_reguly %s dla reguły %d - brak odpowiadającej procedury.', 16, 1, @typ_reguly, @regula_id);

        FETCH NEXT FROM regula_cursor INTO @regula_id, @typ_reguly;
    END

    CLOSE regula_cursor;
    DEALLOCATE regula_cursor;
END
GO
