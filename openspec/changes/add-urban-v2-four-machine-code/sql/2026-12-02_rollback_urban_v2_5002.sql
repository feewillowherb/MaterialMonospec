-- ============================================================================
-- Rollback Script: 回滚 Urban V2 (5002) BasePlatform 数据库变更
-- 注意：仅在确认无 5002 线上授权数据需要保留时执行 DROP TABLE
-- ============================================================================

-- 1. 软删除 JC_Product 中的 5002 产品记录
UPDATE dbo.JC_Product
SET DeleteStatus = 1,
    Status = 0,
    UpdateTime = GETDATE(),
    UpdateUserId = 181,
    UpdateUser = N'凡东管理员'
WHERE ProductCode = '5002'
  AND DeleteStatus = 0;

PRINT '[OK] 已软删除 JC_Product 中 ProductCode = 5002 的记录';

-- 2. 删除槽位子表（如存在）
IF EXISTS (SELECT 1 FROM sys.tables WHERE name = 'JC_ProductAuthoritySlot')
BEGIN
    DROP TABLE dbo.JC_ProductAuthoritySlot;
    PRINT '[OK] 已删除表 dbo.JC_ProductAuthoritySlot';
END;
GO
