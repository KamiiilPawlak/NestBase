-- sp_CorrectMaterialCena.sql
-- Bezpieczna korekta dbo.materialy.cena_za_kg: blokada optymistyczna
-- (zmienia tylko jeśli cena wciąż jest @stara_cena), w transakcji,
-- z OUTPUT starej/nowej wartości, ROLLBACK przy niezgodności (sql/nauka/20).
USE NestBase;
GO

CREATE OR ALTER PROCEDURE dbo.sp_CorrectMaterialCena
    @material_nazwa NVARCHAR(100),
    @stara_cena DECIMAL(12, 4),
    @nowa_cena DECIMAL(12, 4)
AS
BEGIN
    SET NOCOUNT ON;

    IF @nowa_cena <= 0
    BEGIN
        RAISERROR (N'Nowa cena musi być większa od zera.', 16, 1);
        RETURN;
    END

    -- 1. SELECT — wczesne ostrzeżenie, zanim zaczniemy transakcję
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.materialy
        WHERE nazwa = @material_nazwa
            AND cena_za_kg = @stara_cena
    )
    BEGIN
        RAISERROR (N'Materiał %s nie istnieje albo cena_za_kg nie jest już %s - odczytaj aktualną wartość i spróbuj ponownie.', 16, 1, @material_nazwa, @stara_cena);
        RETURN;
    END

    -- 2. BEGIN TRAN
    BEGIN TRAN;

    -- 3. UPDATE...OUTPUT — warunek z kroku 1 powtórzony w WHERE (blokada optymistyczna)
    UPDATE dbo.materialy
    SET cena_za_kg = @nowa_cena
    OUTPUT
        deleted.nazwa,
        deleted.cena_za_kg AS cena_przed,
        inserted.cena_za_kg AS cena_po
    WHERE nazwa = @material_nazwa
        AND cena_za_kg = @stara_cena;

    -- 4. COMMIT/ROLLBACK zależnie od tego, czy UPDATE faktycznie trafił w wiersz
    IF @@ROWCOUNT <> 1
    BEGIN
        ROLLBACK TRAN;
        RAISERROR (N'Korekta nie trafiła w dokładnie jeden wiersz - ktoś zmienił dane w międzyczasie, wycofano transakcję.', 16, 1);
        RETURN;
    END

    COMMIT TRAN;
END
GO
