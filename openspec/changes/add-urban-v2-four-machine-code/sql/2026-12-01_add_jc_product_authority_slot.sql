-- Urban V2 (ProductCode = 5002) Four-Slot Authority Sub-table DDL
-- No physical FK per no-database-fk policy; logical relation via AuthorityId & ProId.

IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'JC_ProductAuthoritySlot')
BEGIN
    CREATE TABLE dbo.JC_ProductAuthoritySlot (
        Id BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        AuthorityId BIGINT NOT NULL,
        ProId NVARCHAR(64) NOT NULL,
        ProductCode INT NOT NULL,
        Slot INT NOT NULL,
        MachineCode NVARCHAR(128) NULL,
        SiteName NVARCHAR(100) NOT NULL,
        CreateTime DATETIME NULL,
        UpdateTime DATETIME NULL
    );

    CREATE UNIQUE INDEX UX_JC_ProductAuthoritySlot_Authority_Slot
        ON dbo.JC_ProductAuthoritySlot (AuthorityId, Slot);

    CREATE INDEX IX_JC_ProductAuthoritySlot_ProId_ProductCode
        ON dbo.JC_ProductAuthoritySlot (ProId, ProductCode);
END;
GO
