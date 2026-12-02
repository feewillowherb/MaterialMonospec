-- ============================================================================
-- Check Script: 验证 Urban V2 (5002) BasePlatform 数据库变更与种子数据
-- ============================================================================

PRINT '===== 检查 Urban V2 (5002) BasePlatform 数据库变更 =====';

-- 1. 检查 JC_ProductAuthoritySlot 表
IF EXISTS (SELECT 1 FROM sys.tables WHERE name = 'JC_ProductAuthoritySlot')
    PRINT '[OK] 表 dbo.JC_ProductAuthoritySlot 已存在';
ELSE
    PRINT '[FAIL] 表 dbo.JC_ProductAuthoritySlot 不存在，请先执行 2026-12-01_add_jc_product_authority_slot.sql';

-- 2. 检查唯一索引 UX_JC_ProductAuthoritySlot_Authority_Slot
IF EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID('dbo.JC_ProductAuthoritySlot')
      AND name = 'UX_JC_ProductAuthoritySlot_Authority_Slot'
      AND is_unique = 1
)
    PRINT '[OK] 唯一索引 UX_JC_ProductAuthoritySlot_Authority_Slot 已存在';
ELSE
    PRINT '[FAIL] 缺少唯一索引 UX_JC_ProductAuthoritySlot_Authority_Slot';

-- 3. 检查 JC_Product 中 5002 产品记录
IF EXISTS (
    SELECT 1 FROM dbo.JC_Product
    WHERE ProductCode = '5002'
      AND DeleteStatus = 0
      AND Status = 1
)
    PRINT '[OK] dbo.JC_Product 已存在启用中的 ProductCode = 5002 记录';
ELSE
    PRINT '[FAIL] dbo.JC_Product 缺少启用中的 ProductCode = 5002 记录，请先执行 2026-12-02_seed_jc_product_urban_v2_5002.sql';

SELECT ProductId, ProductCode, ProductName, OrganizeType, ProductType, Sort, Status, DeleteStatus
FROM dbo.JC_Product
WHERE ProductCode IN ('5001', '5002')
ORDER BY ProductCode;
GO
