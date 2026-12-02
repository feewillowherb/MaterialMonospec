-- ============================================================================
-- Seed Script: 注册 Urban V2（ProductCode = '5002'）产品记录到 dbo.JC_Product
-- 幂等：若 ProductCode = '5002' 且 DeleteStatus = 0 已存在则跳过
-- 优先参考存量 '5001' 记录的 OrganizeType / ProductType / CoId / ExtInt / Sort
-- ============================================================================

IF NOT EXISTS (
    SELECT 1
    FROM dbo.JC_Product
    WHERE ProductCode = '5002'
      AND DeleteStatus = 0
)
BEGIN
    DECLARE @OrganizeType INT = 2; -- 2 = 项目
    DECLARE @ProductType  INT = 2; -- 2 = 新版本
    DECLARE @Sort         INT = 5002;
    DECLARE @CoId         INT = 16;
    DECLARE @ExtInt       INT = 0;

    SELECT TOP 1
        @OrganizeType = OrganizeType,
        @ProductType  = ProductType,
        @Sort         = Sort + 1,
        @CoId         = CASE WHEN CoId > 0 THEN CoId ELSE 16 END,
        @ExtInt       = ExtInt
    FROM dbo.JC_Product
    WHERE ProductCode = '5001'
      AND DeleteStatus = 0
    ORDER BY ProductId ASC;

    INSERT INTO dbo.JC_Product (
        ProductCode,
        ProductName,
        OrganizeType,
        ProductType,
        Sort,
        Url,
        DbConn,
        Status,
        CoId,
        ExtInt,
        DeleteStatus,
        LastLoginUserId,
        LastLoginUser,
        LastLoginTime,
        CallBackUrl,
        Remark,
        CreateUserId,
        CreateUser,
        CreateTime,
        UpdateUserId,
        UpdateTime,
        UpdateUser
    )
    VALUES (
        '5002',
        N'城管地磅称重系统客户端软件V2',
        @OrganizeType,
        @ProductType,
        @Sort,
        NULL,
        NULL,
        1,        -- 启用
        @CoId,
        @ExtInt,
        0,        -- 未删除
        0,
        NULL,
        NULL,
        NULL,
        N'Urban V2 多工控机（固定 4 槽）城管地磅称重系统客户端软件',
        181,
        N'凡东管理员',
        GETDATE(),
        0,
        NULL,
        NULL
    );

    PRINT '[OK] 已插入 JC_Product: ProductCode = 5002（城管地磅称重系统客户端软件V2）';
END
ELSE
BEGIN
    PRINT '[SKIP] JC_Product 中已存在有效的 ProductCode = 5002 记录，跳过插入';
END;
GO
