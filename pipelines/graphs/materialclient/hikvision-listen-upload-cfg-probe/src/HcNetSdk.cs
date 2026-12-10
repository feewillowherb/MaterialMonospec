using System.Runtime.InteropServices;
using System.Text;

namespace HikvisionListenUploadCfgProbe;

internal static class HcNetSdk
{
    public const int NET_DVR_GET_NETCFG_V30 = 1000;
    public const int NET_DVR_SET_NETCFG_V30 = 1001;
    public const int NET_ITS_GET_UPLOAD_CFG = 5065;
    public const int NET_ITS_SET_UPLOAD_CFG = 5066;

    public const int MAX_ETHERNET = 2;
    public const int NAME_LEN = 32;
    public const int PASSWD_LEN = 16;
    public const int MACADDR_LEN = 6;
    public const int MAX_DOMAIN_NAME = 64;

    [DllImport("HCNetSDK.dll")]
    public static extern bool NET_DVR_Init();

    [DllImport("HCNetSDK.dll")]
    public static extern bool NET_DVR_Cleanup();

    [DllImport("HCNetSDK.dll")]
    public static extern int NET_DVR_Login_V40(ref NET_DVR_USER_LOGIN_INFO pLoginInfo,
        ref NET_DVR_DEVICEINFO_V40 lpDeviceInfo);

    [DllImport("HCNetSDK.dll")]
    public static extern bool NET_DVR_Logout(int lUserID);

    [DllImport("HCNetSDK.dll")]
    public static extern uint NET_DVR_GetLastError();

    [DllImport("HCNetSDK.dll")]
    public static extern bool NET_DVR_GetDVRConfig(
        int lUserID, uint dwCommand, int lChannel,
        IntPtr lpOutBuffer, uint dwOutBufferSize, out uint lpBytesReturned);

    [DllImport("HCNetSDK.dll")]
    public static extern bool NET_DVR_SetDVRConfig(
        int lUserID, uint dwCommand, int lChannel,
        IntPtr lpInBuffer, uint dwInBufferSize);

    public static byte[] ToFixedBytes(string value, int size)
    {
        var buf = new byte[size];
        if (!string.IsNullOrEmpty(value))
        {
            var bytes = Encoding.ASCII.GetBytes(value);
            Buffer.BlockCopy(bytes, 0, buf, 0, Math.Min(bytes.Length, size - 1));
        }

        return buf;
    }

    public static string FromIpV4Field(string? sIpV4)
        => string.IsNullOrWhiteSpace(sIpV4) ? "" : sIpV4.Trim('\0', ' ').Trim();

    // Login layouts aligned with MaterialClient HikvisionSdk (known-working Login_V40).
    [StructLayout(LayoutKind.Sequential)]
    public struct NET_DVR_USER_LOGIN_INFO
    {
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 129)]
        public byte[] sDeviceAddress;

        public byte byUseTransport;
        public ushort wPort;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 64)]
        public byte[] sUserName;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 64)]
        public byte[] sPassword;

        public IntPtr cbLoginResult;
        public IntPtr pUser;
        public int bUseAsynLogin;
        public byte byProxyType;
        public byte byUseUTCTime;
        public byte byLoginMode;
        public byte byHttps;
        public int iProxyID;
        public byte byVerifyMode;
        public byte byRes3;
        public ushort wTaskNo;
        public int byRes4;
        public int byRes5;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct NET_DVR_DEVICEINFO_V30
    {
        public int dwSize;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)]
        public byte[] sSerialNumber;

        public int byAlarmInPortNum;
        public int byAlarmOutPortNum;
        public int byDiskNum;
        public int byDVRType;
        public int byChanNum;
        public int byStartChan;
        public int byAudioChanNum;
        public int byIPChanNum;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct NET_DVR_DEVICEINFO_V40
    {
        public NET_DVR_DEVICEINFO_V30 struDeviceV30;
        public int bySupportLock;
        public int byRetryLoginTime;
        public int byPasswordLevel;
        public int byProxyType;
        public int dwSurplusLockTime;
        public int byCharEncodeType;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 2)]
        public byte[] byRes2;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct NET_DVR_IPADDR
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 16)]
        public string sIpV4;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 128)]
        public byte[] byRes;

        public static NET_DVR_IPADDR FromIpv4(string ip)
        {
            return new NET_DVR_IPADDR
            {
                sIpV4 = ip ?? "",
                byRes = new byte[128]
            };
        }
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct NET_DVR_ETHERNET_V30
    {
        public NET_DVR_IPADDR struDVRIP;
        public NET_DVR_IPADDR struDVRIPMask;
        public uint dwNetInterface;
        public ushort wDVRPort;
        public ushort wMTU;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = MACADDR_LEN)]
        public byte[] byMACAddr;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 2)]
        public byte[] byRes;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct NET_DVR_PPPOECFG
    {
        public uint dwPPPOE;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = NAME_LEN)]
        public byte[] sPPPoEUser;

        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = PASSWD_LEN)]
        public string sPPPoEPassword;

        public NET_DVR_IPADDR struPPPoEIP;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct NET_DVR_NETCFG_V30
    {
        public uint dwSize;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = MAX_ETHERNET)]
        public NET_DVR_ETHERNET_V30[] struEtherNet;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 2)]
        public NET_DVR_IPADDR[] struRes1;

        public NET_DVR_IPADDR struAlarmHostIpAddr;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 4)]
        public byte[] byRes2;

        public ushort wAlarmHostIpPort;
        public byte byUseDhcp;
        public byte byRes3;
        public NET_DVR_IPADDR struDnsServer1IpAddr;
        public NET_DVR_IPADDR struDnsServer2IpAddr;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = MAX_DOMAIN_NAME)]
        public byte[] byIpResolver;

        public ushort wIpResolverPort;
        public ushort wHttpPortNo;
        public NET_DVR_IPADDR struMulticastIpAddr;
        public NET_DVR_IPADDR struGatewayIpAddr;
        public NET_DVR_PPPOECFG struPPPoE;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 64)]
        public byte[] byRes;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct NET_ITS_TRAFFIC_DATA_HOST
    {
        public NET_DVR_IPADDR struHostAddr;
        public ushort wHostPort;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 2)]
        public byte[] byRes1;

        public uint dwDataType;
        public byte bySuspendUpload;
        public byte byUploadStrategy;
        public ushort wUploadInterval;
        public uint dwUploadTimeOut;

        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 24)]
        public byte[] byRes;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct NET_ITS_UPLOAD_CFG
    {
        public uint dwSize;
        public NET_ITS_TRAFFIC_DATA_HOST struRemoteDataHost1;
        public NET_ITS_TRAFFIC_DATA_HOST struRemoteDataHost2;
    }
}
