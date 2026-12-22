import fs from 'node:fs';
import path from 'node:path';

function parseArgs(argv: string[]) {
  const result: Record<string, string> = {};
  for (let i = 0; i < argv.length; i += 1) {
    const key = argv[i];
    if (key.startsWith('--') && i + 1 < argv.length) {
      result[key.slice(2)] = argv[i + 1];
      i += 1;
    }
  }
  return result;
}

function sqlStr(value: string | null | undefined): string {
  if (value == null) return 'NULL';
  return `N'${value.replace(/'/g, "''")}'`;
}

function sqlGuid(value: string | null | undefined): string {
  if (value == null) return 'NULL';
  return `'${value}'`;
}

function sqlDec(value: number | null | undefined): string {
  if (value == null) return 'NULL';
  return value.toFixed(6).replace(/\.?0+$/, '');
}

function sqlMoney(value: number | null | undefined): string {
  if (value == null) return 'NULL';
  return value.toFixed(2);
}

const args = parseArgs(process.argv.slice(2));
const proId = args.proId;
const outDir = args.outDir;
if (!proId || !outDir) {
  throw new Error('Usage: plan-reset-seed.ts --proId <guid> --outDir <dir>');
}

const nowUtc = new Date();
const todayStr = new Date(nowUtc.getTime() + 8 * 3600 * 1000).toISOString().slice(0, 10);
const yesterdayStr = new Date(nowUtc.getTime() + 8 * 3600 * 1000 - 86400 * 1000).toISOString().slice(0, 10);
const twoDaysAgoStr = new Date(nowUtc.getTime() + 8 * 3600 * 1000 - 2 * 86400 * 1000).toISOString().slice(0, 10);
const stamp = 'seedreset20261222';

const materials = [
  { id: '50201000-0000-4000-8000-000000000001', name: '再生细骨料', code: 'M-XGL', usage: '路基回填', unit: 'kg' },
  { id: '50201000-0000-4000-8000-000000000002', name: '再生粉料', code: 'M-FL', usage: '稳定土拌合', unit: 'kg' },
  { id: '50201000-0000-4000-8000-000000000003', name: '再生粗骨料', code: 'M-CGL', usage: '垫层回填', unit: 'kg' },
];

const companies = [
  { id: '50202000-0000-4000-8000-000000000001', role: 1, name: '浙江坤舆生态科技有限公司', address: '杭州市余杭区仁和街道启航路18号', contact: '陈经理', phone: '13858010001' },
  { id: '50202000-0000-4000-8000-000000000002', role: 2, name: '杭州临平腾满建筑材料商行（个体工商户）', address: '浙江省杭州市余杭区博园路13号', contact: '周老板', phone: '13858010002' },
  { id: '50202000-0000-4000-8000-000000000003', role: 2, name: '安吉起陆建材有限公司', address: '余杭区闲林街道闲泰路二期道路工程', contact: '林工', phone: '13858010003' },
  { id: '50202000-0000-4000-8000-000000000004', role: 2, name: '浙江锦秋建材有限公司', address: '余杭街道竹园村下舍圩', contact: '沈主管', phone: '13858010004' },
  { id: '50202000-0000-4000-8000-000000000005', role: 2, name: '杭州三野建材有限公司', address: '余杭区径山镇漕桥村杭州径山茶业有限公司内2幢', contact: '吴经理', phone: '13858010005' },
  { id: '50202000-0000-4000-8000-000000000006', role: 2, name: '杭州永武建材有限公司', address: '余杭街道义桥村新庵前100号', contact: '郑工', phone: '13858010006' },
  { id: '50202000-0000-4000-8000-000000000007', role: 3, name: '杭州顺达渣土运输有限公司', address: null as string | null, contact: '王队长', phone: '13958020001' },
  { id: '50202000-0000-4000-8000-000000000008', role: 3, name: '余杭恒通物流有限公司', address: null as string | null, contact: '赵调度', phone: '13958020002' },
  { id: '50202000-0000-4000-8000-000000000009', role: 3, name: '萧山鑫源土石方运输队', address: null as string | null, contact: '孙师傅', phone: '13958020003' },
];

const vehicles = [
  { id: '50203000-0000-4000-8000-000000000001', plate: '浙A8E312', companyId: companies[6].id, companyName: companies[6].name, driver: '张伟', phone: '13758030001', tareKg: 15800, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000002', plate: '浙A9K526', companyId: companies[6].id, companyName: companies[6].name, driver: '李强', phone: '13758030002', tareKg: 16200, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000003', plate: '浙A7M108', companyId: companies[6].id, companyName: companies[6].name, driver: '王军', phone: '13758030003', tareKg: 15450, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000004', plate: '浙A5T639', companyId: companies[7].id, companyName: companies[7].name, driver: '刘洋', phone: '13758030004', tareKg: 16600, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000005', plate: '浙A3W921', companyId: companies[7].id, companyName: companies[7].name, driver: '陈杰', phone: '13758030005', tareKg: 15900, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000006', plate: '浙A6H445', companyId: companies[7].id, companyName: companies[7].name, driver: '杨磊', phone: '13758030006', tareKg: 16100, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000007', plate: '浙A2N817', companyId: companies[8].id, companyName: companies[8].name, driver: '黄勇', phone: '13758030007', tareKg: 14950, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000008', plate: '浙A1P773', companyId: companies[8].id, companyName: companies[8].name, driver: '周明', phone: '13758030008', tareKg: 15300, enabled: 1 },
  { id: '50203000-0000-4000-8000-000000000009', plate: '浙A4R205', companyId: companies[8].id, companyName: companies[8].name, driver: '吴刚', phone: '13758030009', tareKg: 16400, enabled: 0 },
];

const contracts = [
  {
    id: '50204000-0000-4000-8000-000000000001',
    no: 'HT-XNYH-2026-0001',
    signDate: '2026-12-01',
    producerId: companies[0].id,
    producerName: companies[0].name,
    buyerId: companies[1].id,
    buyerName: companies[1].name,
    address: companies[1].address!,
    transporters: [{ id: '50205000-0000-4000-8000-000000000001', companyId: companies[6].id, companyName: companies[6].name }],
    details: [
      { id: '50206000-0000-4000-8000-000000000001', materialId: materials[0].id, materialName: materials[0].name, usage: '道路基层回填', qtyKg: 200000, unitPrice: 75, amount: 15000 },
    ],
    histories: [
      {
        id: '50207000-0000-4000-8000-000000000001',
        version: 1,
        action: 'Created',
        operator: '张工',
        changedAt: '2026-12-01T01:30:00',
        summary: '新建合同',
        changes: [
          { field: 'ContractNo', label: '合同编号', oldValue: null, newValue: 'HT-XNYH-2026-0001' },
          { field: 'BuyerName', label: '购买方', oldValue: null, newValue: companies[1].name },
          { field: 'Material:1', label: '产品明细 · 再生细骨料', oldValue: null, newValue: '总量 200 吨，单价 60 元/吨，金额 12000 元' },
        ],
      },
      {
        id: '50207000-0000-4000-8000-000000000002',
        version: 2,
        action: 'Updated',
        operator: '李经理',
        changedAt: '2026-12-15T06:20:00',
        summary: '修改了 再生细骨料 · 单价(元/吨)',
        changes: [
          { field: 'Material:1:UnitPrice', label: '再生细骨料 · 单价(元/吨)', oldValue: '60', newValue: '75' },
        ],
      },
    ],
  },
  {
    id: '50204000-0000-4000-8000-000000000002',
    no: 'HT-XNYH-2026-0002',
    signDate: '2026-12-05',
    producerId: companies[0].id,
    producerName: companies[0].name,
    buyerId: companies[2].id,
    buyerName: companies[2].name,
    address: companies[2].address!,
    transporters: [{ id: '50205000-0000-4000-8000-000000000002', companyId: companies[7].id, companyName: companies[7].name }],
    details: [
      { id: '50206000-0000-4000-8000-000000000002', materialId: materials[0].id, materialName: materials[0].name, usage: '闲泰路二期路基', qtyKg: 80000, unitPrice: 68, amount: 5440 },
    ],
    histories: [
      {
        id: '50207000-0000-4000-8000-000000000003',
        version: 1,
        action: 'Created',
        operator: '张工',
        changedAt: '2026-12-05T02:00:00',
        summary: '新建合同',
        changes: [
          { field: 'ContractNo', label: '合同编号', oldValue: null, newValue: 'HT-XNYH-2026-0002' },
          { field: 'BuyerName', label: '购买方', oldValue: null, newValue: companies[2].name },
          { field: 'Material:2', label: '产品明细 · 再生细骨料', oldValue: null, newValue: '总量 300 吨，单价 68 元/吨，金额 20400 元' },
        ],
      },
      {
        id: '50207000-0000-4000-8000-000000000004',
        version: 2,
        action: 'Updated',
        operator: '张工',
        changedAt: '2026-12-18T08:10:00',
        summary: '修改了 再生细骨料 · 总量(吨)',
        changes: [
          { field: 'Material:2:Quantity', label: '再生细骨料 · 总量(吨)', oldValue: '300', newValue: '80' },
        ],
      },
    ],
  },
  {
    id: '50204000-0000-4000-8000-000000000003',
    no: 'HT-XNYH-2026-0003',
    signDate: '2026-12-10',
    producerId: companies[0].id,
    producerName: companies[0].name,
    buyerId: companies[3].id,
    buyerName: companies[3].name,
    address: companies[3].address!,
    transporters: [
      { id: '50205000-0000-4000-8000-000000000003', companyId: companies[6].id, companyName: companies[6].name },
      { id: '50205000-0000-4000-8000-000000000004', companyId: companies[7].id, companyName: companies[7].name },
    ],
    details: [
      { id: '50206000-0000-4000-8000-000000000003', materialId: materials[0].id, materialName: materials[0].name, usage: '场坪垫层', qtyKg: 200000, unitPrice: 65, amount: 13000 },
      { id: '50206000-0000-4000-8000-000000000004', materialId: materials[1].id, materialName: materials[1].name, usage: '水稳拌合', qtyKg: 150000, unitPrice: 50, amount: 7500 },
    ],
    histories: [
      {
        id: '50207000-0000-4000-8000-000000000005',
        version: 1,
        action: 'Created',
        operator: '张工',
        changedAt: '2026-12-10T03:00:00',
        summary: '新建合同',
        changes: [
          { field: 'ContractNo', label: '合同编号', oldValue: null, newValue: 'HT-XNYH-2026-0003' },
          { field: 'BuyerName', label: '购买方', oldValue: null, newValue: companies[3].name },
          { field: 'Transporters', label: '运输方', oldValue: null, newValue: `${companies[6].name}、${companies[7].name}` },
        ],
      },
    ],
  },
  {
    id: '50204000-0000-4000-8000-000000000004',
    no: 'HT-XNYH-2026-0004',
    signDate: '2026-12-16',
    producerId: companies[0].id,
    producerName: companies[0].name,
    buyerId: companies[4].id,
    buyerName: companies[4].name,
    address: companies[4].address!,
    transporters: [{ id: '50205000-0000-4000-8000-000000000005', companyId: companies[8].id, companyName: companies[8].name }],
    details: [
      { id: '50206000-0000-4000-8000-000000000005', materialId: materials[2].id, materialName: materials[2].name, usage: '厂区硬化垫层', qtyKg: 180000, unitPrice: 55, amount: 9900 },
    ],
    histories: [
      {
        id: '50207000-0000-4000-8000-000000000006',
        version: 1,
        action: 'Created',
        operator: '张工',
        changedAt: '2026-12-16T04:00:00',
        summary: '新建合同',
        changes: [
          { field: 'ContractNo', label: '合同编号', oldValue: null, newValue: 'HT-XNYH-2026-0004' },
          { field: 'BuyerName', label: '购买方', oldValue: null, newValue: companies[4].name },
        ],
      },
    ],
  },
  {
    id: '50204000-0000-4000-8000-000000000005',
    no: 'HT-XNYH-2026-0005',
    signDate: '2026-12-20',
    producerId: companies[0].id,
    producerName: companies[0].name,
    buyerId: companies[5].id,
    buyerName: companies[5].name,
    address: companies[5].address!,
    transporters: [{ id: '50205000-0000-4000-8000-000000000006', companyId: companies[6].id, companyName: companies[6].name }],
    details: [
      { id: '50206000-0000-4000-8000-000000000006', materialId: materials[0].id, materialName: materials[0].name, usage: '工程回填', qtyKg: 240000, unitPrice: 62, amount: 14880 },
    ],
    histories: [
      {
        id: '50207000-0000-4000-8000-000000000007',
        version: 1,
        action: 'Created',
        operator: '张工',
        changedAt: '2026-12-20T05:00:00',
        summary: '新建合同',
        changes: [
          { field: 'ContractNo', label: '合同编号', oldValue: null, newValue: 'HT-XNYH-2026-0005' },
          { field: 'BuyerName', label: '购买方', oldValue: null, newValue: companies[5].name },
        ],
      },
    ],
  },
];

// 14 条运输单：12 条已收货（带事实锁价）+ 2 条待收货
const transports = [
  // 合同 1：前 3 车按旧价 60 元/吨锁定，后 2 车按新价 75 元/吨锁定
  { id: '50208000-0000-4000-8000-000000000001', src: 'seed-tr-01', v: vehicles[0], weighedAt: `${twoDaysAgoStr} 08:15:00`, grossKg: 38280, c: contracts[0], d: contracts[0].details[0], recvAt: `${twoDaysAgoStr} 09:05:00`, price: 60 },
  { id: '50208000-0000-4000-8000-000000000002', src: 'seed-tr-02', v: vehicles[1], weighedAt: `${twoDaysAgoStr} 10:20:00`, grossKg: 38700, c: contracts[0], d: contracts[0].details[0], recvAt: `${twoDaysAgoStr} 11:10:00`, price: 60 },
  { id: '50208000-0000-4000-8000-000000000003', src: 'seed-tr-03', v: vehicles[2], weighedAt: `${yesterdayStr} 08:30:00`, grossKg: 37970, c: contracts[0], d: contracts[0].details[0], recvAt: `${yesterdayStr} 09:20:00`, price: 60 },
  { id: '50208000-0000-4000-8000-000000000004', src: 'seed-tr-04', v: vehicles[0], weighedAt: `${todayStr} 08:10:00`, grossKg: 38300, c: contracts[0], d: contracts[0].details[0], recvAt: `${todayStr} 08:55:00`, price: 75 },
  { id: '50208000-0000-4000-8000-000000000005', src: 'seed-tr-05', v: vehicles[1], weighedAt: `${todayStr} 09:05:00`, grossKg: 38700, c: contracts[0], d: contracts[0].details[0], recvAt: `${todayStr} 09:45:00`, price: 75 },

  // 合同 2：4 车合计 92.4 吨，超过合同当前总量 80 吨（触发超总量）
  { id: '50208000-0000-4000-8000-000000000006', src: 'seed-tr-06', v: vehicles[3], weighedAt: `${twoDaysAgoStr} 13:10:00`, grossKg: 39800, c: contracts[1], d: contracts[1].details[0], recvAt: `${twoDaysAgoStr} 14:00:00`, price: 68 },
  { id: '50208000-0000-4000-8000-000000000007', src: 'seed-tr-07', v: vehicles[4], weighedAt: `${yesterdayStr} 10:15:00`, grossKg: 39100, c: contracts[1], d: contracts[1].details[0], recvAt: `${yesterdayStr} 11:05:00`, price: 68 },
  { id: '50208000-0000-4000-8000-000000000008', src: 'seed-tr-08', v: vehicles[5], weighedAt: `${yesterdayStr} 14:40:00`, grossKg: 39200, c: contracts[1], d: contracts[1].details[0], recvAt: `${yesterdayStr} 15:25:00`, price: 68 },
  { id: '50208000-0000-4000-8000-000000000009', src: 'seed-tr-09', v: vehicles[3], weighedAt: `${todayStr} 08:40:00`, grossKg: 39500, c: contracts[1], d: contracts[1].details[0], recvAt: `${todayStr} 09:20:00`, price: 68 },

  // 合同 3：2 车细骨料 + 1 车粉料
  { id: '50208000-0000-4000-8000-000000000010', src: 'seed-tr-10', v: vehicles[2], weighedAt: `${yesterdayStr} 16:00:00`, grossKg: 38450, c: contracts[2], d: contracts[2].details[0], recvAt: `${yesterdayStr} 16:45:00`, price: 65 },
  { id: '50208000-0000-4000-8000-000000000011', src: 'seed-tr-11', v: vehicles[4], weighedAt: `${todayStr} 07:50:00`, grossKg: 38900, c: contracts[2], d: contracts[2].details[0], recvAt: `${todayStr} 08:30:00`, price: 65 },
  { id: '50208000-0000-4000-8000-000000000012', src: 'seed-tr-12', v: vehicles[5], weighedAt: `${todayStr} 08:25:00`, grossKg: 37950, c: contracts[2], d: contracts[2].details[1], recvAt: `${todayStr} 09:10:00`, price: 50 },

  // 2 车今天待收货（未关联/未收货，供现场收货锁价测试）
  { id: '50208000-0000-4000-8000-000000000013', src: 'seed-tr-13', v: vehicles[6], weighedAt: `${todayStr} 09:30:00`, grossKg: 37250, c: null, d: null, recvAt: null, price: null },
  { id: '50208000-0000-4000-8000-000000000014', src: 'seed-tr-14', v: vehicles[7], weighedAt: `${todayStr} 09:45:00`, grossKg: 37800, c: null, d: null, recvAt: null, price: null },
];

const previewSql = `SET NOCOUNT ON;
DECLARE @ProId uniqueidentifier = '${proId}';
SELECT 'gov5020=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.GovProjects WHERE SourceProId = @ProId AND ProductCode = 5020 AND IsDeleted = 0;
SELECT 'companies=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.RecycleCompanies WHERE ProId = @ProId;
SELECT 'materials=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.RecycleMaterials WHERE ProId = @ProId;
SELECT 'vehicles=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.RecycleVehicles WHERE ProId = @ProId;
SELECT 'contracts=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.RecycleContracts WHERE ProId = @ProId;
SELECT 'histories=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.RecycleContractHistories WHERE ProId = @ProId;
SELECT 'transports=' + CAST(COUNT(*) AS varchar(20)) FROM dbo.RecycleTransportRecords WHERE ProId = @ProId;
`;

const lines: string[] = [
  'SET NOCOUNT ON;',
  'SET XACT_ABORT ON;',
  `DECLARE @ProId uniqueidentifier = '${proId}';`,
  'DECLARE @GovCount int = (SELECT COUNT(*) FROM dbo.GovProjects WHERE SourceProId = @ProId AND ProductCode = 5020 AND IsDeleted = 0);',
  "IF @GovCount <> 1 THROW 51001, 'bound-5020-count-invalid', 1;",
  'BEGIN TRAN;',
  'DELETE FROM dbo.RecycleContractHistories WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleContractMaterials WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleContractTransporters WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleContracts WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleTransportRecords WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleDailyProductions WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleVehicles WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleCompanies WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleMaterials WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleSyncAttempts WHERE ProId = @ProId;',
  'DELETE FROM dbo.RecycleAttachments WHERE ProId = @ProId;',
];

for (const m of materials) {
  lines.push(
    `INSERT INTO dbo.RecycleMaterials (Id, ProId, Name, Code, DefaultUsage, Unit, IsEnabled, ExtraProperties, ConcurrencyStamp, CreationTime, IsDeleted) VALUES (${sqlGuid(m.id)}, @ProId, ${sqlStr(m.name)}, ${sqlStr(m.code)}, ${sqlStr(m.usage)}, ${sqlStr(m.unit)}, 1, N'{}', N'${stamp}', SYSUTCDATETIME(), 0);`,
  );
}

for (const c of companies) {
  lines.push(
    `INSERT INTO dbo.RecycleCompanies (Id, ProId, Role, Name, Address, ContactPhone, ContactName, IsEnabled, ExtraProperties, ConcurrencyStamp, CreationTime, IsDeleted) VALUES (${sqlGuid(c.id)}, @ProId, ${c.role}, ${sqlStr(c.name)}, ${sqlStr(c.address)}, ${sqlStr(c.phone)}, ${sqlStr(c.contact)}, 1, N'{}', N'${stamp}', SYSUTCDATETIME(), 0);`,
  );
}

for (const v of vehicles) {
  lines.push(
    `INSERT INTO dbo.RecycleVehicles (Id, ProId, PlateNumber, OwnerName, TransporterCompanyId, TransporterCompanyName, TransporterName, ContactPhone, TareWeightKg, IsEnabled, ExtraProperties, ConcurrencyStamp, CreationTime, IsDeleted) VALUES (${sqlGuid(v.id)}, @ProId, ${sqlStr(v.plate)}, NULL, ${sqlGuid(v.companyId)}, ${sqlStr(v.companyName)}, ${sqlStr(v.driver)}, ${sqlStr(v.phone)}, ${sqlDec(v.tareKg)}, ${v.enabled}, N'{}', N'${stamp}', SYSUTCDATETIME(), 0);`,
  );
}

for (const c of contracts) {
  lines.push(
    `INSERT INTO dbo.RecycleContracts (Id, ProId, ContractNo, SignDate, ProducerCompanyId, ProducerName, BuyerCompanyId, BuyerName, ShipAddress, SyncStatus, LastSyncedAt, ExtraProperties, ConcurrencyStamp, CreationTime, IsDeleted) VALUES (${sqlGuid(c.id)}, @ProId, ${sqlStr(c.no)}, '${c.signDate}', ${sqlGuid(c.producerId)}, ${sqlStr(c.producerName)}, ${sqlGuid(c.buyerId)}, ${sqlStr(c.buyerName)}, ${sqlStr(c.address)}, 0, NULL, N'{}', N'${stamp}', SYSUTCDATETIME(), 0);`,
  );
  for (const t of c.transporters) {
    lines.push(
      `INSERT INTO dbo.RecycleContractTransporters (Id, ProId, ContractId, CompanyId, CompanyName, CreationTime, IsDeleted) VALUES (${sqlGuid(t.id)}, @ProId, ${sqlGuid(c.id)}, ${sqlGuid(t.companyId)}, ${sqlStr(t.companyName)}, SYSUTCDATETIME(), 0);`,
    );
  }
  for (const d of c.details) {
    lines.push(
      `INSERT INTO dbo.RecycleContractMaterials (Id, ProId, ContractId, MaterialId, MaterialName, Unit, Usage, QuantityKg, UnitPrice, Amount, CreationTime, IsDeleted) VALUES (${sqlGuid(d.id)}, @ProId, ${sqlGuid(c.id)}, ${sqlGuid(d.materialId)}, ${sqlStr(d.materialName)}, N'kg', ${sqlStr(d.usage)}, ${sqlDec(d.qtyKg)}, ${sqlDec(d.unitPrice)}, ${sqlMoney(d.amount)}, SYSUTCDATETIME(), 0);`,
    );
  }
  const snapshotJson = JSON.stringify({
    id: c.id,
    contractNo: c.no,
    signDate: c.signDate,
    producerName: c.producerName,
    buyerName: c.buyerName,
    shipAddress: c.address,
    transporters: c.transporters.map((x) => x.companyName),
    materials: c.details.map((d) => ({
      id: d.id,
      materialName: d.materialName,
      quantityTonnes: d.qtyKg / 1000,
      unitPrice: d.unitPrice,
      amount: d.amount,
    })),
  });
  for (const h of c.histories) {
    lines.push(
      `INSERT INTO dbo.RecycleContractHistories (Id, ProId, ContractId, Version, Action, OperatorId, OperatorName, ChangedAt, Summary, ChangesJson, SnapshotJson) VALUES (${sqlGuid(h.id)}, @ProId, ${sqlGuid(c.id)}, ${h.version}, ${sqlStr(h.action)}, NULL, ${sqlStr(h.operator)}, '${h.changedAt}', ${sqlStr(h.summary)}, ${sqlStr(JSON.stringify(h.changes))}, ${sqlStr(snapshotJson)});`,
    );
  }
}

for (const tr of transports) {
  const netKg = tr.grossKg - tr.v.tareKg;
  const amount = tr.price != null ? Math.round((netKg / 1000) * tr.price * 100) / 100 : null;
  lines.push(
    `INSERT INTO dbo.RecycleTransportRecords (Id, ProId, SourceClientId, SourceRecordId, PlateNumber, WeighedAt, GrossWeightKg, TareWeightKg, NetWeightKg, QuantityKg, OwnerName, TransporterName, ContractId, ContractMaterialId, MaterialId, ContractNo, MaterialName, UnloadPoint, ReceivingTime, UnitPricePerTonne, Amount, SyncStatus, LastSyncedAt, ExtraProperties, ConcurrencyStamp, CreationTime, IsDeleted) VALUES (${sqlGuid(tr.id)}, @ProId, N'seed-lab-138', ${sqlStr(tr.src)}, ${sqlStr(tr.v.plate)}, '${tr.weighedAt}', ${sqlDec(tr.grossKg)}, ${sqlDec(tr.v.tareKg)}, ${sqlDec(netKg)}, NULL, NULL, ${sqlStr(tr.v.driver)}, ${sqlGuid(tr.c?.id)}, ${sqlGuid(tr.d?.id)}, ${sqlGuid(tr.d?.materialId)}, ${sqlStr(tr.c?.no)}, ${sqlStr(tr.d?.materialName)}, ${sqlStr(tr.c?.address)}, ${tr.recvAt ? `'${tr.recvAt}'` : 'NULL'}, ${sqlDec(tr.price)}, ${sqlMoney(amount)}, 0, NULL, N'{}', N'${stamp}', SYSUTCDATETIME(), 0);`,
  );
}

lines.push('COMMIT TRAN;');
lines.push('GO');
lines.push(previewSql);

fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(path.join(outDir, 'seed.preview.sql'), previewSql, 'utf8');
fs.writeFileSync(path.join(outDir, 'seed.apply.sql'), `${lines.join('\n')}\n`, 'utf8');
fs.writeFileSync(
  path.join(outDir, 'plan.json'),
  `${JSON.stringify(
    {
      planned: {
        materials: materials.length,
        companies: companies.length,
        vehicles: vehicles.length,
        contracts: contracts.length,
        histories: contracts.reduce((acc, c) => acc + c.histories.length, 0),
        transports: transports.length,
      },
    },
    null,
    2,
  )}\n`,
  'utf8',
);
