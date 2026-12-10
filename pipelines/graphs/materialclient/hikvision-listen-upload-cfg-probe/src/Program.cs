using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using HikvisionListenUploadCfgProbe;

static int Fail(string code, string message)
{
    Console.Error.WriteLine($"[{code}] {message}");
    return 2;
}

var argsMap = ParseArgs(args);
if (!argsMap.TryGetValue("run", out var runDir) || string.IsNullOrWhiteSpace(runDir))
    return Fail("usage", "Required: --run <dir> --device-host <ip> --user <u> --password <p> [--listen-host] [--listen-port 9960] [--apply]");

Directory.CreateDirectory(runDir);

var deviceHost = Req(argsMap, "device-host");
var devicePort = ParseUShort(Get(argsMap, "device-port", "8000"), 8000);
var user = Req(argsMap, "user");
var password = Req(argsMap, "password");
var listenPort = ParseUShort(Get(argsMap, "listen-port", "9960"), 9960);
var itsHostIndex = ParseInt(Get(argsMap, "its-host-index", "1"), 1);
var itsChannel = ParseInt(Get(argsMap, "its-channel", "1"), 1);
var apply = argsMap.ContainsKey("apply");
var listenHost = Get(argsMap, "listen-host", "");
if (string.IsNullOrWhiteSpace(listenHost))
{
    listenHost = PickLocalIpv4OnSameSlash24(deviceHost) ?? "";
    if (string.IsNullOrWhiteSpace(listenHost))
        return Fail("listen-host", "listenHost empty and no local IPv4 on same /24 as deviceHost; set --listen-host");
}

var git = Get(argsMap, "git", "");
var summary = new Summary
{
    RunDir = Path.GetFileName(runDir.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)),
    DeviceHost = deviceHost,
    DevicePort = devicePort,
    User = user,
    ListenHost = listenHost,
    ListenPort = listenPort,
    ItsHostIndex = itsHostIndex,
    ItsChannel = itsChannel,
    Apply = apply,
    Git = git,
    StartedAt = DateTimeOffset.Now.ToString("O")
};

Console.WriteLine($"[probe] device={deviceHost}:{devicePort} listenTarget={listenHost}:{listenPort} apply={apply}");

if (!HcNetSdk.NET_DVR_Init())
{
    summary.Result = "blocked";
    summary.Error = $"NET_DVR_Init failed err={HcNetSdk.NET_DVR_GetLastError()}";
    WriteEvidence(runDir, summary, null, null);
    return Fail("sdk-init", summary.Error);
}

var loginInfo = new HcNetSdk.NET_DVR_USER_LOGIN_INFO
{
    sDeviceAddress = HcNetSdk.ToFixedBytes(deviceHost, 129),
    sUserName = HcNetSdk.ToFixedBytes(user, 64),
    sPassword = HcNetSdk.ToFixedBytes(password, 64),
    wPort = devicePort,
    bUseAsynLogin = 0
};
var deviceInfo = new HcNetSdk.NET_DVR_DEVICEINFO_V40
{
    struDeviceV30 = new HcNetSdk.NET_DVR_DEVICEINFO_V30
    {
        sSerialNumber = new byte[48]
    },
    byRes2 = new byte[2]
};

var userId = HcNetSdk.NET_DVR_Login_V40(ref loginInfo, ref deviceInfo);
if (userId < 0)
{
    var err = HcNetSdk.NET_DVR_GetLastError();
    summary.Result = "blocked";
    summary.LoginOk = false;
    summary.Error = $"Login failed err={err}";
    HcNetSdk.NET_DVR_Cleanup();
    WriteEvidence(runDir, summary, null, null);
    return Fail("login", summary.Error);
}

summary.LoginOk = true;
summary.UserId = userId;
Console.WriteLine($"[probe] login ok userId={userId}");

Snapshot? before = null;
Snapshot? after = null;
try
{
    before = CaptureSnapshot(userId, itsChannel, itsHostIndex);
    WriteJson(Path.Combine(runDir, "before.json"), before);
    summary.NetcfgGetOk = before.Netcfg.Ok;
    summary.ItsUploadGetOk = before.ItsUpload.Ok;
    summary.BeforeAlarmHost = before.Netcfg.AlarmHost;
    summary.BeforeItsHost1 = before.ItsUpload.Host1;
    summary.BeforeItsHost2 = before.ItsUpload.Host2;
    Console.WriteLine($"[probe] NETCFG_V30 get ok={before.Netcfg.Ok} err={before.Netcfg.ErrorCode} alarm={before.Netcfg.AlarmHost}");
    Console.WriteLine($"[probe] ITS_UPLOAD get ok={before.ItsUpload.Ok} err={before.ItsUpload.ErrorCode} host1={before.ItsUpload.Host1} host2={before.ItsUpload.Host2}");

    if (!before.Netcfg.Ok && !before.ItsUpload.Ok)
    {
        summary.Result = "fail";
        summary.Error = "Both NETCFG_V30 and ITS_UPLOAD_CFG Get failed";
        WriteEvidence(runDir, summary, before, null);
        return 1;
    }

    if (!apply)
    {
        summary.Result = "pass";
        summary.Note = "Read-only Get completed. Re-run with --apply to Set listen target.";
        WriteEvidence(runDir, summary, before, null);
        Console.WriteLine("[probe] result=pass (get-only)");
        return 0;
    }

    var setPaths = new List<string>();
    var setErrors = new List<string>();

    if (before.Netcfg.Ok && before.Netcfg.Raw is not null)
    {
        var cfg = before.Netcfg.Raw.Value;
        cfg.struAlarmHostIpAddr = HcNetSdk.NET_DVR_IPADDR.FromIpv4(listenHost);
        cfg.wAlarmHostIpPort = listenPort;
        if (SetStruct(userId, HcNetSdk.NET_DVR_SET_NETCFG_V30, unchecked((int)0xFFFFFFFF), cfg, out var setErr))
        {
            setPaths.Add("NETCFG_V30.alarmHost");
            Console.WriteLine("[probe] SET NETCFG_V30 alarm host ok");
        }
        else
        {
            setErrors.Add($"NETCFG_V30 Set failed err={setErr}");
            Console.WriteLine($"[probe] SET NETCFG_V30 failed err={setErr}");
        }
    }

    if (before.ItsUpload.Ok && before.ItsUpload.Raw is not null)
    {
        var cfg = before.ItsUpload.Raw.Value;
        if (itsHostIndex == 2)
        {
            cfg.struRemoteDataHost2.struHostAddr = HcNetSdk.NET_DVR_IPADDR.FromIpv4(listenHost);
            cfg.struRemoteDataHost2.wHostPort = listenPort;
            if (cfg.struRemoteDataHost2.dwDataType == 0)
                cfg.struRemoteDataHost2.dwDataType = 0xFFFFFFFF;
            cfg.struRemoteDataHost2.bySuspendUpload = 0;
        }
        else
        {
            cfg.struRemoteDataHost1.struHostAddr = HcNetSdk.NET_DVR_IPADDR.FromIpv4(listenHost);
            cfg.struRemoteDataHost1.wHostPort = listenPort;
            if (cfg.struRemoteDataHost1.dwDataType == 0)
                cfg.struRemoteDataHost1.dwDataType = 0xFFFFFFFF;
            cfg.struRemoteDataHost1.bySuspendUpload = 0;
        }

        if (SetStruct(userId, HcNetSdk.NET_ITS_SET_UPLOAD_CFG, itsChannel, cfg, out var setErr))
        {
            setPaths.Add($"ITS_UPLOAD.host{itsHostIndex}");
            Console.WriteLine($"[probe] SET ITS_UPLOAD host{itsHostIndex} ok");
        }
        else
        {
            setErrors.Add($"ITS_UPLOAD Set failed err={setErr}");
            Console.WriteLine($"[probe] SET ITS_UPLOAD failed err={setErr}");
        }
    }

    summary.SetPaths = setPaths;
    summary.SetErrors = setErrors;
    summary.SetOk = setPaths.Count > 0;

    after = CaptureSnapshot(userId, itsChannel, itsHostIndex);
    WriteJson(Path.Combine(runDir, "after.json"), after);
    summary.AfterAlarmHost = after.Netcfg.AlarmHost;
    summary.AfterItsHost1 = after.ItsUpload.Host1;
    summary.AfterItsHost2 = after.ItsUpload.Host2;

    var target = $"{listenHost}:{listenPort}";
    var matchAlarm = string.Equals(after.Netcfg.AlarmHost, target, StringComparison.OrdinalIgnoreCase);
    var matchIts = itsHostIndex == 2
        ? string.Equals(after.ItsUpload.Host2, target, StringComparison.OrdinalIgnoreCase)
        : string.Equals(after.ItsUpload.Host1, target, StringComparison.OrdinalIgnoreCase);
    summary.VerifyMatchesListenTarget = (setPaths.Contains("NETCFG_V30.alarmHost") && matchAlarm)
                                        || (setPaths.Exists(p => p.StartsWith("ITS_UPLOAD", StringComparison.Ordinal)) && matchIts);

    if (summary.SetOk && summary.VerifyMatchesListenTarget)
    {
        summary.Result = "pass";
        WriteEvidence(runDir, summary, before, after);
        Console.WriteLine("[probe] result=pass (apply verified)");
        return 0;
    }

    summary.Result = "fail";
    summary.Error = summary.SetOk
        ? "Set reported ok but re-Get did not match listen target"
        : string.Join("; ", setErrors);
    WriteEvidence(runDir, summary, before, after);
    Console.WriteLine($"[probe] result=fail {summary.Error}");
    return 1;
}
finally
{
    HcNetSdk.NET_DVR_Logout(userId);
    HcNetSdk.NET_DVR_Cleanup();
}

static Snapshot CaptureSnapshot(int userId, int itsChannel, int itsHostIndex)
{
    var snap = new Snapshot { CapturedAt = DateTimeOffset.Now.ToString("O"), ItsHostIndex = itsHostIndex };

    var netcfg = new HcNetSdk.NET_DVR_NETCFG_V30();
    var netcfgOk = GetStruct(userId, HcNetSdk.NET_DVR_GET_NETCFG_V30, unchecked((int)0xFFFFFFFF), ref netcfg, out var netcfgErr, out _);
    snap.Netcfg = new NetcfgView
    {
        Ok = netcfgOk,
        ErrorCode = netcfgOk ? 0 : netcfgErr,
        AlarmHost = netcfgOk
            ? $"{HcNetSdk.FromIpV4Field(netcfg.struAlarmHostIpAddr.sIpV4)}:{netcfg.wAlarmHostIpPort}"
            : null,
        HttpPort = netcfgOk ? netcfg.wHttpPortNo : null,
        Gateway = netcfgOk ? HcNetSdk.FromIpV4Field(netcfg.struGatewayIpAddr.sIpV4) : null,
        Eth0Ip = netcfgOk && netcfg.struEtherNet is { Length: > 0 }
            ? HcNetSdk.FromIpV4Field(netcfg.struEtherNet[0].struDVRIP.sIpV4)
            : null,
        Raw = netcfgOk ? netcfg : null
    };

    var its = new HcNetSdk.NET_ITS_UPLOAD_CFG();
    var itsOk = GetStruct(userId, HcNetSdk.NET_ITS_GET_UPLOAD_CFG, itsChannel, ref its, out var itsErr, out _);
    snap.ItsUpload = new ItsUploadView
    {
        Ok = itsOk,
        ErrorCode = itsOk ? 0 : itsErr,
        Channel = itsChannel,
        Host1 = itsOk
            ? $"{HcNetSdk.FromIpV4Field(its.struRemoteDataHost1.struHostAddr.sIpV4)}:{its.struRemoteDataHost1.wHostPort}"
            : null,
        Host2 = itsOk
            ? $"{HcNetSdk.FromIpV4Field(its.struRemoteDataHost2.struHostAddr.sIpV4)}:{its.struRemoteDataHost2.wHostPort}"
            : null,
        Host1DataType = itsOk ? its.struRemoteDataHost1.dwDataType : null,
        Host1Suspend = itsOk ? its.struRemoteDataHost1.bySuspendUpload : null,
        Raw = itsOk ? its : null
    };

    return snap;
}

static bool GetStruct<T>(int userId, uint command, int channel, ref T value, out uint errorCode, out uint bytesReturned)
    where T : struct
{
    var size = Marshal.SizeOf<T>();
    var ptr = Marshal.AllocHGlobal(size);
    try
    {
        // zero + set dwSize when present
        for (var i = 0; i < size; i++) Marshal.WriteByte(ptr, i, 0);
        if (HasDwSizeField(typeof(T)))
            Marshal.WriteInt32(ptr, size);

        var ok = HcNetSdk.NET_DVR_GetDVRConfig(userId, command, channel, ptr, (uint)size, out bytesReturned);
        if (!ok)
        {
            errorCode = HcNetSdk.NET_DVR_GetLastError();
            value = default;
            return false;
        }

        value = Marshal.PtrToStructure<T>(ptr)!;
        errorCode = 0;
        return true;
    }
    finally
    {
        Marshal.FreeHGlobal(ptr);
    }
}

static bool SetStruct<T>(int userId, uint command, int channel, T value, out uint errorCode)
    where T : struct
{
    var size = Marshal.SizeOf<T>();
    var ptr = Marshal.AllocHGlobal(size);
    try
    {
        if (HasDwSizeField(typeof(T)))
        {
            // ensure dwSize is current
            var boxed = (object)value;
            typeof(T).GetField("dwSize")!.SetValue(boxed, (uint)size);
            value = (T)boxed;
        }

        Marshal.StructureToPtr(value, ptr, false);
        var ok = HcNetSdk.NET_DVR_SetDVRConfig(userId, command, channel, ptr, (uint)size);
        if (!ok)
        {
            errorCode = HcNetSdk.NET_DVR_GetLastError();
            return false;
        }

        errorCode = 0;
        return true;
    }
    finally
    {
        Marshal.FreeHGlobal(ptr);
    }
}

static bool HasDwSizeField(Type t) => t.GetField("dwSize") is not null;

static Dictionary<string, string> ParseArgs(string[] argv)
{
    var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
    for (var i = 0; i < argv.Length; i++)
    {
        var a = argv[i];
        if (!a.StartsWith("--", StringComparison.Ordinal)) continue;
        var key = a[2..];
        if (i + 1 < argv.Length && !argv[i + 1].StartsWith("--", StringComparison.Ordinal))
        {
            map[key] = argv[++i];
        }
        else
        {
            map[key] = "true";
        }
    }

    return map;
}

static string Get(Dictionary<string, string> map, string key, string fallback)
    => map.TryGetValue(key, out var v) && !string.IsNullOrWhiteSpace(v) ? v : fallback;

static string Req(Dictionary<string, string> map, string key)
{
    if (!map.TryGetValue(key, out var v) || string.IsNullOrWhiteSpace(v))
        throw new ArgumentException($"Missing --{key}");
    return v;
}

static ushort ParseUShort(string s, ushort fallback)
    => ushort.TryParse(s, out var v) ? v : fallback;

static int ParseInt(string s, int fallback)
    => int.TryParse(s, out var v) ? v : fallback;

static string? PickLocalIpv4OnSameSlash24(string deviceHost)
{
    if (!IPAddress.TryParse(deviceHost, out var deviceIp) || deviceIp.AddressFamily != AddressFamily.InterNetwork)
        return null;
    var deviceBytes = deviceIp.GetAddressBytes();
    foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
    {
        if (ni.OperationalStatus != OperationalStatus.Up) continue;
        if (ni.NetworkInterfaceType is NetworkInterfaceType.Loopback) continue;
        foreach (var ua in ni.GetIPProperties().UnicastAddresses)
        {
            if (ua.Address.AddressFamily != AddressFamily.InterNetwork) continue;
            var b = ua.Address.GetAddressBytes();
            if (b[0] == deviceBytes[0] && b[1] == deviceBytes[1] && b[2] == deviceBytes[2])
                return ua.Address.ToString();
        }
    }

    return null;
}

static void WriteJson(string path, object value)
{
    var opts = new JsonSerializerOptions
    {
        WriteIndented = true,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
    };
    File.WriteAllText(path, JsonSerializer.Serialize(value, opts), Encoding.UTF8);
}

static void WriteEvidence(string runDir, Summary summary, Snapshot? before, Snapshot? after)
{
    summary.FinishedAt = DateTimeOffset.Now.ToString("O");
    WriteJson(Path.Combine(runDir, "summary.json"), summary);

    var sb = new StringBuilder();
    sb.AppendLine("# hikvision-listen-upload-cfg-probe");
    sb.AppendLine();
    sb.AppendLine($"- result: `{summary.Result}`");
    sb.AppendLine($"- device: `{summary.DeviceHost}:{summary.DevicePort}`");
    sb.AppendLine($"- listenTarget: `{summary.ListenHost}:{summary.ListenPort}`");
    sb.AppendLine($"- apply: `{summary.Apply}`");
    sb.AppendLine($"- loginOk: `{summary.LoginOk}`");
    sb.AppendLine($"- netcfgGetOk: `{summary.NetcfgGetOk}` beforeAlarm=`{summary.BeforeAlarmHost}` afterAlarm=`{summary.AfterAlarmHost}`");
    sb.AppendLine($"- itsUploadGetOk: `{summary.ItsUploadGetOk}` beforeHost1=`{summary.BeforeItsHost1}` afterHost1=`{summary.AfterItsHost1}`");
    if (summary.SetPaths is { Count: > 0 })
        sb.AppendLine($"- setPaths: `{string.Join(", ", summary.SetPaths)}`");
    if (!string.IsNullOrWhiteSpace(summary.Error))
        sb.AppendLine($"- error: {summary.Error}");
    if (!string.IsNullOrWhiteSpace(summary.Note))
        sb.AppendLine($"- note: {summary.Note}");
    sb.AppendLine();
    sb.AppendLine("Password omitted from evidence.");
    File.WriteAllText(Path.Combine(runDir, "report.md"), sb.ToString(), Encoding.UTF8);
}

sealed class Summary
{
    public string? RunDir { get; set; }
    public string? Result { get; set; }
    public string? DeviceHost { get; set; }
    public int DevicePort { get; set; }
    public string? User { get; set; }
    public string? ListenHost { get; set; }
    public int ListenPort { get; set; }
    public int ItsHostIndex { get; set; }
    public int ItsChannel { get; set; }
    public bool Apply { get; set; }
    public bool LoginOk { get; set; }
    public int? UserId { get; set; }
    public bool NetcfgGetOk { get; set; }
    public bool ItsUploadGetOk { get; set; }
    public string? BeforeAlarmHost { get; set; }
    public string? AfterAlarmHost { get; set; }
    public string? BeforeItsHost1 { get; set; }
    public string? BeforeItsHost2 { get; set; }
    public string? AfterItsHost1 { get; set; }
    public string? AfterItsHost2 { get; set; }
    public bool SetOk { get; set; }
    public List<string>? SetPaths { get; set; }
    public List<string>? SetErrors { get; set; }
    public bool VerifyMatchesListenTarget { get; set; }
    public string? Error { get; set; }
    public string? Note { get; set; }
    public string? Git { get; set; }
    public string? StartedAt { get; set; }
    public string? FinishedAt { get; set; }
}

sealed class Snapshot
{
    public string? CapturedAt { get; set; }
    public int ItsHostIndex { get; set; }
    public NetcfgView Netcfg { get; set; } = new();
    public ItsUploadView ItsUpload { get; set; } = new();
}

sealed class NetcfgView
{
    public bool Ok { get; set; }
    public uint ErrorCode { get; set; }
    public string? AlarmHost { get; set; }
    public ushort? HttpPort { get; set; }
    public string? Gateway { get; set; }
    public string? Eth0Ip { get; set; }

    [JsonIgnore]
    public HcNetSdk.NET_DVR_NETCFG_V30? Raw { get; set; }
}

sealed class ItsUploadView
{
    public bool Ok { get; set; }
    public uint ErrorCode { get; set; }
    public int Channel { get; set; }
    public string? Host1 { get; set; }
    public string? Host2 { get; set; }
    public uint? Host1DataType { get; set; }
    public byte? Host1Suspend { get; set; }

    [JsonIgnore]
    public HcNetSdk.NET_ITS_UPLOAD_CFG? Raw { get; set; }
}
